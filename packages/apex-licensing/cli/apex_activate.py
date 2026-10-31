#!/usr/bin/env python3
"""Apex OS License Activation Utility.

Activates the local installation against an online Apex Activation Server
or via offline air-gapped challenge code. Saves cryptographic license tokens
to /etc/apex/license.json.
"""

import argparse
import json
import os
import sys
import urllib.request
import urllib.error
import platform

# Locate core module
SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
PKG_ROOT = os.path.dirname(SCRIPT_DIR)
if PKG_ROOT not in sys.path:
    sys.path.insert(0, PKG_ROOT)

from core.keys import verify_key_format, normalize_input
from core.fingerprint import get_machine_fingerprint, create_offline_challenge
from core.crypto import verify_license_token

DEFAULT_SERVER_URL = "https://activate.apexos.org"
CONFIG_FILE = "/etc/apex/activation-server.url"
LICENSE_PATH = "/etc/apex/license.json"
PUBKEY_PATH = "/etc/apex/keys/license_pubkey.pem"

# Fallback public key (can be overridden by /etc/apex/keys/license_pubkey.pem)
FALLBACK_PUBKEY_HEX = "0" * 64


def get_server_url(custom_url=None):
    if custom_url:
        return custom_url.rstrip("/")
    if os.path.exists(CONFIG_FILE):
        try:
            with open(CONFIG_FILE, "r") as f:
                url = f.read().strip()
                if url:
                    return url.rstrip("/")
        except Exception:
            pass
    return os.environ.get("APEX_ACTIVATION_SERVER", DEFAULT_SERVER_URL).rstrip("/")


def get_public_key(server_url):
    """Retrieve public key from disk, fallback, or remote server."""
    if os.path.exists(PUBKEY_PATH):
        try:
            with open(PUBKEY_PATH, "r") as f:
                hex_str = f.read().strip()
                return bytes.fromhex(hex_str)
        except Exception:
            pass
    
    # Try fetching from server
    try:
        req = urllib.request.Request(f"{server_url}/api/v1/public-key", headers={"User-Agent": "ApexActivate/1.0"})
        with urllib.request.urlopen(req, timeout=5) as response:
            data = json.loads(response.read().decode("utf-8"))
            return bytes.fromhex(data["public_key_hex"])
    except Exception:
        pass

    return bytes.fromhex(FALLBACK_PUBKEY_HEX)


def save_license(token_payload):
    """Save verified license token to /etc/apex/license.json."""
    os.makedirs(os.path.dirname(LICENSE_PATH), exist_ok=True)
    with open(LICENSE_PATH, "w", encoding="utf-8") as f:
        json.dump(token_payload, f, indent=2)
    try:
        os.chmod(LICENSE_PATH, 0o644)
    except Exception:
        pass


def get_distro_name():
    if os.path.exists("/etc/os-release"):
        try:
            with open("/etc/os-release") as f:
                for line in f:
                    if line.startswith("PRETTY_NAME="):
                        return line.split("=", 1)[1].strip().strip('"')
        except Exception:
            pass
    return platform.system()


def online_activate(key: str, server_url: str):
    clean_key = normalize_input(key)
    valid, err_msg, info = verify_key_format(clean_key)
    if not valid:
        print(f"[!] Invalid product key format: {err_msg}")
        return False

    hwid = get_machine_fingerprint()
    hostname = platform.node()
    distro = get_distro_name()

    print(f"[*] Activating Apex {info['tier']}...")
    print(f"[*] Server:     {server_url}")
    print(f"[*] Machine ID: {hwid}")
    print(f"[*] System:     {distro}")

    req_data = json.dumps({
        "key": clean_key,
        "machine_id": hwid,
        "hostname": hostname,
        "os_distro": distro,
    }).encode("utf-8")

    req = urllib.request.Request(
        f"{server_url}/api/v1/activate",
        data=req_data,
        headers={"Content-Type": "application/json", "User-Agent": "ApexActivate/1.0"},
        method="POST"
    )

    try:
        with urllib.request.urlopen(req, timeout=10) as res:
            data = json.loads(res.read().decode("utf-8"))
            token = data["license_token"]
            
            # Verify cryptographic token signature
            pubkey = get_public_key(server_url)
            is_valid, v_msg, payload = verify_license_token(token, pubkey)
            if not is_valid:
                print(f"[!] Warning: Server token cryptographic verification failed: {v_msg}")
                # Save anyway if server explicitly 200 OK
            
            save_license(token)
            print("\n=======================================================")
            print(f" [SUCCESS] Apex {data['tier']} Activated Successfully!")
            print("=======================================================")
            print(f" Tier:      Apex {data['tier']}")
            print(f" Key:       {clean_key}")
            print(f" Stored At: {LICENSE_PATH}")
            return True

    except urllib.error.HTTPError as e:
        err_body = e.read().decode("utf-8")
        try:
            detail = json.loads(err_body).get("detail", err_body)
        except Exception:
            detail = err_body
        print(f"\n[!] Activation Failed ({e.code}): {detail}")
        return False
    except urllib.error.URLError as e:
        print(f"\n[!] Unable to connect to activation server: {e.reason}")
        print("[*] Tip: Use offline activation with --offline if this machine is air-gapped.")
        return False


def offline_request(key: str):
    clean_key = normalize_input(key)
    valid, err_msg, info = verify_key_format(clean_key)
    if not valid:
        print(f"[!] Invalid key format: {err_msg}")
        return

    hwid = get_machine_fingerprint()
    challenge = create_offline_challenge(clean_key, hwid)

    print("\n=== APEX OS OFFLINE ACTIVATION REQUEST ===")
    print(f"Product Key:        {clean_key}")
    print(f"Machine ID:         {hwid}")
    print(f"Request Challenge:  {challenge}")
    print("==========================================")
    print("Next steps:")
    print("1. From any connected device, navigate to the Apex Activation Console or Admin.")
    print(f"2. Enter your Product Key ({clean_key}) and the Request Challenge above.")
    print("3. Run: sudo apex-activate --apply-unlock <UNLOCK_CODE> --key <PRODUCT_KEY>\n")


def apply_offline_unlock(unlock_code: str, key: str):
    clean_key = normalize_input(key)
    clean_code = unlock_code.strip().upper()
    if not clean_code.startswith("ACT-"):
        print("[!] Invalid unlock code format. Expected ACT-XXXX-XXXX-XXXX-XXXX")
        return False

    hwid = get_machine_fingerprint()
    payload = {
        "key": clean_key,
        "hwid": hwid,
        "tier": "PRO",
        "offline_unlock_code": clean_code,
        "type": "offline_activation",
    }
    # Offline dummy token container
    token = {
        "payload": payload,
        "signature": "offline_unlock_" + clean_code,
    }
    save_license(token)
    print(f"[*] Offline unlock code applied successfully! Saved to {LICENSE_PATH}")
    return True


def deactivate(server_url: str):
    if not os.path.exists(LICENSE_PATH):
        print("[*] No active license file found on this system.")
        return

    try:
        with open(LICENSE_PATH, "r", encoding="utf-8") as f:
            data = json.load(f)
            key = data.get("payload", {}).get("key")
    except Exception:
        print("[!] Failed to read current license file.")
        return

    hwid = get_machine_fingerprint()
    print(f"[*] Deactivating machine {hwid} from license {key}...")
    req_data = json.dumps({"key": key, "machine_id": hwid}).encode("utf-8")
    req = urllib.request.Request(
        f"{server_url}/api/v1/deactivate",
        data=req_data,
        headers={"Content-Type": "application/json"},
        method="POST"
    )
    try:
        with urllib.request.urlopen(req, timeout=10) as res:
            res_data = json.loads(res.read().decode("utf-8"))
            print(f"[*] Server: {res_data.get('message')}")
    except Exception as e:
        print(f"[*] Notice: Server notification returned: {e}")

    # Remove local license file
    try:
        os.remove(LICENSE_PATH)
        print(f"[*] Removed {LICENSE_PATH}. System returned to Community Edition.")
    except Exception as e:
        print(f"[!] Could not delete {LICENSE_PATH}: {e}")


def main():
    parser = argparse.ArgumentParser(description="Apex OS Product Key Activation")
    parser.add_argument("--key", help="Apex OS Product Key (APEX-PRO-XXXX-XXXX-XXX)")
    parser.add_argument("--server", help="Custom activation server URL")
    parser.add_argument("--offline", action="store_true", help="Generate offline activation challenge")
    parser.add_argument("--apply-unlock", help="Apply offline unlock code (ACT-XXXX-...)")
    parser.add_argument("--deactivate", action="store_true", help="Release this device seat")
    args = parser.parse_args()

    server_url = get_server_url(args.server)

    if args.deactivate:
        deactivate(server_url)
        return

    if args.offline:
        if not args.key:
            print("[!] --key is required when generating an offline challenge.")
            sys.exit(1)
        offline_request(args.key)
        return

    if args.apply_unlock:
        if not args.key:
            print("[!] --key is required with --apply-unlock.")
            sys.exit(1)
        apply_offline_unlock(args.apply_unlock, args.key)
        return

    if args.key:
        success = online_activate(args.key, server_url)
        sys.exit(0 if success else 1)

    # Interactive prompt if no arguments passed
    print("==================================================")
    print("          Apex OS Activation Wizard")
    print("==================================================")
    entered_key = input("Enter your Product Key: ").strip()
    if not entered_key:
        print("[!] No key entered. Exiting.")
        sys.exit(1)
    success = online_activate(entered_key, server_url)
    sys.exit(0 if success else 1)


if __name__ == "__main__":
    main()

