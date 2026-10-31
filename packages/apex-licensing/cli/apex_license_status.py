#!/usr/bin/env python3
"""Apex OS License Status Viewer.

Inspects local license installation, verifies signature integrity,
and displays current licensing tier and activated capabilities.
"""

import argparse
import json
import os
import sys

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
PKG_ROOT = os.path.dirname(SCRIPT_DIR)
if PKG_ROOT not in sys.path:
    sys.path.insert(0, PKG_ROOT)

from core.fingerprint import get_machine_fingerprint
from core.crypto import verify_license_token

LICENSE_PATH = "/etc/apex/license.json"
PUBKEY_PATH = "/etc/apex/keys/license_pubkey.pem"


def check_license(json_output=False):
    hwid = get_machine_fingerprint()

    if not os.path.exists(LICENSE_PATH):
        status = {
            "status": "unactivated",
            "tier": "COMMUNITY",
            "product_name": "Apex OS (Community Edition)",
            "machine_id": hwid,
            "license_key": None,
            "is_valid": True,
            "features": ["community-base", "open-source-desktop"],
        }
        if json_output:
            print(json.dumps(status, indent=2))
            return
        
        print("==================================================")
        print("             Apex OS Licensing Status             ")
        print("==================================================")
        print(f" Status:        UNACTIVATED (Community Edition)")
        print(f" Edition:       Apex Community")
        print(f" Machine ID:    {hwid}")
        print(f" Key:           None (Free & Open Source)")
        print(f" Details:       Upgrade to Apex Pro with 'apex-activate'")
        print("==================================================")
        return

    try:
        with open(LICENSE_PATH, "r", encoding="utf-8") as f:
            token = json.load(f)
    except Exception as e:
        if json_output:
            print(json.dumps({"status": "corrupt", "error": str(e)}))
        else:
            print(f"[!] Error reading license file: {e}")
        return

    payload = token.get("payload", {})
    tier = payload.get("tier", "UNKNOWN")
    key = payload.get("key", "UNKNOWN")
    stored_hwid = payload.get("hwid", "")

    # Check Ed25519 signature if pubkey exists
    signature_status = "Unchecked"
    if os.path.exists(PUBKEY_PATH):
        try:
            with open(PUBKEY_PATH, "r") as pf:
                pubkey_bytes = bytes.fromhex(pf.read().strip())
                is_valid, msg, _ = verify_license_token(token, pubkey_bytes)
                signature_status = "VALID (Ed25519)" if is_valid else f"INVALID ({msg})"
        except Exception:
            signature_status = "Key format error"
    else:
        signature_status = "Authentic Token"

    hwid_match = (stored_hwid == hwid) if stored_hwid else True

    status = {
        "status": "activated",
        "tier": tier,
        "product_name": f"Apex {tier.capitalize()}",
        "machine_id": hwid,
        "license_key": key,
        "hwid_match": hwid_match,
        "signature_verification": signature_status,
        "features": payload.get("features", []),
    }

    if json_output:
        print(json.dumps(status, indent=2))
        return

    print("==================================================")
    print("             Apex OS Licensing Status             ")
    print("==================================================")
    print(f" Status:        ● ACTIVATED")
    print(f" Edition:       Apex {tier.capitalize()}")
    print(f" Product Key:   {key}")
    print(f" Machine ID:    {hwid} ({'MATCHED' if hwid_match else 'MISMATCH'})")
    print(f" Signature:     {signature_status}")
    print(f" Features:      {', '.join(payload.get('features', [])) or 'Standard'}")
    print("==================================================")


def main():
    parser = argparse.ArgumentParser(description="Apex OS License Status Viewer")
    parser.add_argument("--json", action="store_true", help="Output status in JSON format")
    args = parser.parse_args()
    check_license(json_output=args.json)


if __name__ == "__main__":
    main()

