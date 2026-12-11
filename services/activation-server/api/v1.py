"""Apex Activation Server API Endpoints (v1)."""

import os
import sys
import time
from typing import Dict, Any, List, Optional

try:
    from fastapi import APIRouter, HTTPException, Request
except ImportError:
    class HTTPException(Exception):
        def __init__(self, status_code: int, detail: str = ""):
            super().__init__(detail)
            self.status_code = status_code
            self.detail = detail

    class Request:
        client: Any = None

    class APIRouter:
        def get(self, _path: str, **_kwargs: Any):
            return lambda fn: fn

        def post(self, _path: str, **_kwargs: Any):
            return lambda fn: fn

try:
    from pydantic import BaseModel, Field
except ImportError:
    def Field(default: Any = None, **_kwargs: Any) -> Any:
        return default

    class BaseModel:
        def __init__(self, **kwargs: Any):
            for cls in reversed(self.__class__.__mro__):
                for attr, val in cls.__dict__.items():
                    if not attr.startswith("_") and not callable(val):
                        setattr(self, attr, val)
            for k, v in kwargs.items():
                setattr(self, k, v)

# Ensure packages/apex-licensing is on path
BASE_DIR = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
PKG_PATH = os.path.join(BASE_DIR, "packages", "apex-licensing")
if PKG_PATH not in sys.path:
    sys.path.insert(0, PKG_PATH)

from core.keys import verify_key_format, generate_key, normalize_input
from core.crypto import sign_license_payload
from database import get_db_connection

router = APIRouter()

# Global keys initialized on server startup
SERVER_PRIVATE_SEED: bytes = b""
SERVER_PUBLIC_KEY: bytes = b""


# --- Request/Response Schemas ---

class ActivateRequest(BaseModel):
    key: str
    machine_id: str
    hostname: Optional[str] = "apex-node"
    os_distro: Optional[str] = "Apex OS"


class VerifyRequest(BaseModel):
    key: str
    machine_id: str


class DeactivateRequest(BaseModel):
    key: str
    machine_id: str


class OfflineChallengeRequest(BaseModel):
    key: str
    challenge: str


class GenerateKeysRequest(BaseModel):
    tier: str = "PRO"
    count: int = Field(default=5, ge=1, le=100)
    max_activations: int = Field(default=3, ge=1, le=1000)
    notes: Optional[str] = ""


class RevokeKeyRequest(BaseModel):
    key: str


class UnbindDeviceRequest(BaseModel):
    key: str
    machine_id: str


# --- Public Client Endpoints ---

@router.get("/public-key")
def get_public_key():
    """Retrieve the server's Ed25519 public key."""
    return {
        "algorithm": "Ed25519",
        "public_key_hex": SERVER_PUBLIC_KEY.hex(),
    }


@router.post("/activate")
def activate_device(req: ActivateRequest, request: Request):
    """Activate a device with a product key and return a cryptographically signed license."""
    clean_key = normalize_input(req.key)
    valid, err_msg, info = verify_key_format(clean_key)
    if not valid:
        raise HTTPException(status_code=400, detail=f"Invalid product key: {err_msg}")

    client_ip = request.client.host if request.client else "127.0.0.1"
    now = int(time.time())

    conn = get_db_connection()
    try:
        cur = conn.cursor()
        cur.execute("SELECT * FROM licenses WHERE key = ?", (clean_key,))
        lic = cur.fetchone()

        if not lic:
            # Auto-provision if community key, otherwise 404
            if info["tier"] == "COMMUNITY":
                cur.execute(
                    "INSERT INTO licenses (key, tier, max_activations, is_active, notes, created_at) VALUES (?, ?, 999999, 1, 'Auto-provisioned Community', ?)",
                    (clean_key, "COMMUNITY", now)
                )
                conn.commit()
                cur.execute("SELECT * FROM licenses WHERE key = ?", (clean_key,))
                lic = cur.fetchone()
            else:
                raise HTTPException(status_code=404, detail="Product key not registered on this activation server")

        if not lic["is_active"]:
            raise HTTPException(status_code=403, detail="This product key has been revoked or suspended")

        tier = lic["tier"]
        max_act = lic["max_activations"]

        # Check existing activation for this device
        cur.execute("SELECT * FROM activations WHERE key = ? AND machine_id = ?", (clean_key, req.machine_id))
        existing = cur.fetchone()

        if existing:
            # Device already registered: refresh timestamp
            cur.execute("UPDATE activations SET last_seen = ?, hostname = ?, os_distro = ?, ip_address = ? WHERE id = ?",
                        (now, req.hostname, req.os_distro, client_ip, existing["id"]))
            conn.commit()
        else:
            # New device: check seat count
            cur.execute("SELECT COUNT(*) as count FROM activations WHERE key = ?", (clean_key,))
            current_count = cur.fetchone()["count"]
            if current_count >= max_act:
                raise HTTPException(
                    status_code=403,
                    detail=f"License seat limit reached ({current_count}/{max_act} devices active). Please deactivate an existing machine first."
                )

            cur.execute(
                "INSERT INTO activations (key, machine_id, hostname, os_distro, ip_address, activated_at, last_seen) VALUES (?, ?, ?, ?, ?, ?, ?)",
                (clean_key, req.machine_id, req.hostname, req.os_distro, client_ip, now, now)
            )
            conn.commit()

        # Sign license payload
        payload = {
            "key": clean_key,
            "hwid": req.machine_id,
            "tier": tier,
            "issued_at": now,
            "issuer": "Apex OS Activation Authority",
            "features": [
                f"tier:{tier.lower()}",
                "kernel-performance-tuning",
                "multimedia-codecs-unlocked",
                "apex-control-center-pro",
            ]
        }
        signed_token = sign_license_payload(payload, SERVER_PRIVATE_SEED)

        return {
            "status": "success",
            "message": f"Apex {tier.capitalize()} successfully activated",
            "tier": tier,
            "license_token": signed_token,
        }

    finally:
        conn.close()


@router.post("/verify")
def verify_activation(req: VerifyRequest):
    """Verify license status and update device last_seen heartbeat."""
    clean_key = normalize_input(req.key)
    conn = get_db_connection()
    try:
        cur = conn.cursor()
        cur.execute("SELECT * FROM licenses WHERE key = ?", (clean_key,))
        lic = cur.fetchone()
        if not lic or not lic["is_active"]:
            return {"valid": False, "reason": "License not active or revoked"}

        cur.execute("SELECT * FROM activations WHERE key = ? AND machine_id = ?", (clean_key, req.machine_id))
        act = cur.fetchone()
        if not act:
            return {"valid": False, "reason": "Device not registered for this license key"}

        now = int(time.time())
        cur.execute("UPDATE activations SET last_seen = ? WHERE id = ?", (now, act["id"]))
        conn.commit()

        return {
            "valid": True,
            "tier": lic["tier"],
            "activated_at": act["activated_at"],
            "last_seen": now,
        }
    finally:
        conn.close()


@router.post("/deactivate")
def deactivate_device(req: DeactivateRequest):
    """Release a machine seat so the key can be transferred to a new computer."""
    clean_key = normalize_input(req.key)
    conn = get_db_connection()
    try:
        cur = conn.cursor()
        cur.execute("DELETE FROM activations WHERE key = ? AND machine_id = ?", (clean_key, req.machine_id))
        conn.commit()
        if cur.rowcount > 0:
            return {"status": "success", "message": "Device successfully unbound. Seat freed."}
        else:
            return {"status": "ignored", "message": "Device was not bound to this key"}
    finally:
        conn.close()


@router.post("/offline-challenge")
def solve_offline_challenge(req: OfflineChallengeRequest):
    """Solve an offline activation challenge code generated by an air-gapped PC."""
    clean_key = normalize_input(req.key)
    valid, err_msg, info = verify_key_format(clean_key)
    if not valid:
        raise HTTPException(status_code=400, detail=f"Invalid key: {err_msg}")

    parts = req.challenge.strip().split("-")
    if len(parts) != 4 or parts[0] != "REQ":
        raise HTTPException(status_code=400, detail="Invalid challenge format. Expected: REQ-<SIG>-<KEY_SN>-<HWID_SHORT>")

    now = int(time.time())
    # Generate matching offline unlock code
    import hashlib
    data = f"{clean_key}:{req.challenge}".encode("utf-8")
    unlock_token = hashlib.sha256(b"APEX_OFFLINE_UNLOCK:" + data).hexdigest()[:16].upper()
    unlock_code = f"ACT-{unlock_token[:4]}-{unlock_token[4:8]}-{unlock_token[8:12]}-{unlock_token[12:16]}"

    return {
        "status": "success",
        "key": clean_key,
        "tier": info["tier"],
        "challenge": req.challenge,
        "unlock_code": unlock_code,
    }


# --- Admin Dashboard Endpoints ---

@router.get("/admin/stats")
def get_admin_stats():
    """Retrieve high-level activation metrics and distribution breakdown."""
    conn = get_db_connection()
    try:
        cur = conn.cursor()
        cur.execute("SELECT COUNT(*) FROM licenses")
        total_keys = cur.fetchone()[0]

        cur.execute("SELECT COUNT(*) FROM licenses WHERE is_active = 1")
        active_keys = cur.fetchone()[0]

        cur.execute("SELECT COUNT(*) FROM activations")
        total_activations = cur.fetchone()[0]

        # Breakdown by tier
        cur.execute("SELECT tier, COUNT(*) as count FROM licenses GROUP BY tier")
        tier_counts = {row["tier"]: row["count"] for row in cur.fetchall()}

        # Breakdown by OS distro
        cur.execute("SELECT os_distro, COUNT(*) as count FROM activations GROUP BY os_distro ORDER BY count DESC LIMIT 10")
        distro_counts = {row["os_distro"] or "Unknown": row["count"] for row in cur.fetchall()}

        return {
            "total_keys": total_keys,
            "active_keys": active_keys,
            "total_activations": total_activations,
            "tier_counts": tier_counts,
            "distro_counts": distro_counts,
        }
    finally:
        conn.close()


@router.get("/admin/keys")
def list_keys(search: Optional[str] = None, limit: int = 50):
    """Search and list license keys with current seat count and device details."""
    conn = get_db_connection()
    try:
        cur = conn.cursor()
        if search:
            query = """
                SELECT l.*, COUNT(a.id) as used_seats 
                FROM licenses l 
                LEFT JOIN activations a ON l.key = a.key
                WHERE l.key LIKE ? OR l.notes LIKE ? OR l.tier LIKE ?
                GROUP BY l.key 
                ORDER BY l.created_at DESC LIMIT ?
            """
            s = f"%{search}%"
            cur.execute(query, (s, s, s, limit))
        else:
            query = """
                SELECT l.*, COUNT(a.id) as used_seats 
                FROM licenses l 
                LEFT JOIN activations a ON l.key = a.key
                GROUP BY l.key 
                ORDER BY l.created_at DESC LIMIT ?
            """
            cur.execute(query, (limit,))

        rows = cur.fetchall()
        keys_list = []
        for r in rows:
            keys_list.append({
                "key": r["key"],
                "tier": r["tier"],
                "used_seats": r["used_seats"],
                "max_activations": r["max_activations"],
                "is_active": bool(r["is_active"]),
                "notes": r["notes"],
                "created_at": r["created_at"],
            })

        return {"keys": keys_list}
    finally:
        conn.close()


@router.post("/admin/keys/generate")
def admin_generate_keys(req: GenerateKeysRequest):
    """Generate a batch of keys with custom tier and seat quota."""
    conn = get_db_connection()
    now = int(time.time())
    created_keys = []
    try:
        cur = conn.cursor()
        for _ in range(req.count):
            key = generate_key(req.tier)
            cur.execute(
                "INSERT INTO licenses (key, tier, max_activations, is_active, notes, created_at) VALUES (?, ?, ?, 1, ?, ?)",
                (key, req.tier.upper(), req.max_activations, req.notes, now)
            )
            created_keys.append(key)
        conn.commit()
        return {
            "status": "success",
            "count": len(created_keys),
            "tier": req.tier.upper(),
            "keys": created_keys,
        }
    finally:
        conn.close()


@router.post("/admin/keys/revoke")
def admin_revoke_key(req: RevokeKeyRequest):
    """Instantly revoke a license key and all active devices."""
    clean_key = normalize_input(req.key)
    conn = get_db_connection()
    try:
        cur = conn.cursor()
        cur.execute("UPDATE licenses SET is_active = 0 WHERE key = ?", (clean_key,))
        conn.commit()
        if cur.rowcount > 0:
            return {"status": "success", "message": f"Key {clean_key} revoked"}
        raise HTTPException(status_code=404, detail="Key not found")
    finally:
        conn.close()


@router.post("/admin/activations/unbind")
def admin_unbind_device(req: UnbindDeviceRequest):
    """Admin unbind of a specific machine from a license key."""
    conn = get_db_connection()
    try:
        cur = conn.cursor()
        cur.execute("DELETE FROM activations WHERE key = ? AND machine_id = ?", (req.key, req.machine_id))
        conn.commit()
        return {"status": "success", "message": "Device successfully unbound"}
    finally:
        conn.close()
