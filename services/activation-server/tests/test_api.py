"""Unit & Integration tests for Apex Activation Server API (Zero-dependency pure Python runner)."""

import os
import sys
import tempfile
import time

# Configure paths
SERVER_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
REPO_ROOT = os.path.dirname(os.path.dirname(SERVER_DIR))
PKG_PATH = os.path.join(REPO_ROOT, "packages", "apex-licensing")

if SERVER_DIR not in sys.path:
    sys.path.insert(0, SERVER_DIR)
if PKG_PATH not in sys.path:
    sys.path.insert(0, PKG_PATH)

# Use isolated temp database for tests
temp_db = tempfile.NamedTemporaryFile(suffix=".db", delete=False)
temp_db.close()
os.environ["APEX_DB_PATH"] = temp_db.name

from database import init_db
import api.v1 as api_v1
from core.crypto import verify_license_token
from core.fingerprint import create_offline_challenge


class DummyClient:
    host = "127.0.0.1"


class DummyRequest:
    client = DummyClient()


def setup():
    """Initialize test database and server keys."""
    priv, pub = init_db()
    api_v1.SERVER_PRIVATE_SEED = priv
    api_v1.SERVER_PUBLIC_KEY = pub


def teardown():
    """Clean up temp database."""
    try:
        os.remove(temp_db.name)
    except Exception:
        pass


def test_public_key():
    data = api_v1.get_public_key()
    assert data["algorithm"] == "Ed25519"
    assert "public_key_hex" in data
    assert len(data["public_key_hex"]) == 64
    print("  [OK] test_public_key passed")


def test_generate_keys():
    req = api_v1.GenerateKeysRequest(tier="PRO", count=2, max_activations=2, notes="Test Key Batch")
    data = api_v1.admin_generate_keys(req)
    assert data["status"] == "success"
    assert data["count"] == 2
    assert len(data["keys"]) == 2
    assert data["tier"] == "PRO"
    assert data["keys"][0].startswith("APEX-PRO-")
    print("  [OK] test_generate_keys passed")


def test_device_activation_flow():
    # 1. Generate 1 PRO key with max 2 seats
    req_gen = api_v1.GenerateKeysRequest(tier="PRO", count=1, max_activations=2, notes="Seat Limit Test")
    test_key = api_v1.admin_generate_keys(req_gen)["keys"][0]

    # 2. Activate Device 1
    req_act1 = api_v1.ActivateRequest(
        key=test_key,
        machine_id="hw_device_0001",
        hostname="workstation-1",
        os_distro="Apex Edge 44"
    )
    d1 = api_v1.activate_device(req_act1, DummyRequest())
    assert d1["status"] == "success"
    assert d1["tier"] == "PRO"
    token = d1["license_token"]

    # Verify cryptographic signature using server's public key
    pub_bytes = bytes.fromhex(api_v1.get_public_key()["public_key_hex"])
    valid, msg, payload = verify_license_token(token, pub_bytes)
    assert valid, f"License token signature invalid: {msg}"
    assert payload["hwid"] == "hw_device_0001"

    # 3. Activate Device 2 (allowed, 2nd seat)
    req_act2 = api_v1.ActivateRequest(
        key=test_key,
        machine_id="hw_device_0002",
        hostname="laptop-2",
        os_distro="Apex Pulse 24.04"
    )
    d2 = api_v1.activate_device(req_act2, DummyRequest())
    assert d2["status"] == "success"

    # 4. Activate Device 3 (MUST FAIL with 403 - limit reached)
    req_act3 = api_v1.ActivateRequest(
        key=test_key,
        machine_id="hw_device_0003",
        hostname="server-3",
        os_distro="Apex Iron 9"
    )
    limit_hit = False
    try:
        api_v1.activate_device(req_act3, DummyRequest())
    except api_v1.HTTPException as e:
        if e.status_code == 403 and "seat limit reached" in e.detail:
            limit_hit = True
    assert limit_hit, "Expected HTTPException 403 seat limit reached"

    # 5. Re-activation from Device 1 should SUCCEED without counting as a 3rd device
    act1_repeat = api_v1.activate_device(req_act1, DummyRequest())
    assert act1_repeat["status"] == "success"

    # 6. Deactivate Device 1 (freeing up 1 seat)
    deact = api_v1.deactivate_device(api_v1.DeactivateRequest(key=test_key, machine_id="hw_device_0001"))
    assert deact["status"] == "success"

    # 7. Device 3 should now be able to activate
    act3_retry = api_v1.activate_device(req_act3, DummyRequest())
    assert act3_retry["status"] == "success"
    print("  [OK] test_device_activation_flow passed")


def test_offline_challenge_solver():
    gen = api_v1.admin_generate_keys(api_v1.GenerateKeysRequest(tier="CREATOR", count=1))
    key = gen["keys"][0]
    challenge = create_offline_challenge(key, "hw_airgapped12345")

    req = api_v1.OfflineChallengeRequest(key=key, challenge=challenge)
    data = api_v1.solve_offline_challenge(req)
    assert data["status"] == "success"
    assert data["unlock_code"].startswith("ACT-")
    print("  [OK] test_offline_challenge_solver passed")


def test_admin_stats():
    data = api_v1.get_admin_stats()
    assert data["total_keys"] > 0
    assert data["active_keys"] > 0
    assert data["total_activations"] > 0
    print("  [OK] test_admin_stats passed")


import unittest


class TestActivationServerAPI(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        setup()

    @classmethod
    def tearDownClass(cls):
        teardown()

    def test_01_public_key(self):
        test_public_key()

    def test_02_generate_keys(self):
        test_generate_keys()

    def test_03_device_activation_flow(self):
        test_device_activation_flow()

    def test_04_offline_challenge_solver(self):
        test_offline_challenge_solver()

    def test_05_admin_stats(self):
        test_admin_stats()


if __name__ == "__main__":
    setup()
    test_public_key()
    test_generate_keys()
    test_device_activation_flow()
    test_offline_challenge_solver()
    test_admin_stats()
    teardown()
    print("\nALL ACTIVATION SERVER API TESTS PASSED SUCCESSFULLY!")
