"""Apex OS Apply License Job Module for Calamares Installer.

Executes during target filesystem installation. Writes license metadata
and product key to /etc/apex/license.json on the destination root partition.
"""

import os
import json

try:
    import libcalamares
except ImportError:
    class DummyGS:
        def value(self, k):
            return "/tmp/mock-root" if k == "rootMountPoint" else ""
    class libcalamares:
        globalstorage = DummyGS()


def run():
    """Write license file into target installation root."""
    root_mount = libcalamares.globalstorage.value("rootMountPoint")
    if not root_mount or not os.path.isdir(root_mount):
        return (f"Invalid rootMountPoint: {root_mount}", 1)

    key = libcalamares.globalstorage.value("apex_product_key") or ""
    tier = libcalamares.globalstorage.value("apex_tier") or "COMMUNITY"

    target_apex_dir = os.path.join(root_mount, "etc", "apex")
    os.makedirs(target_apex_dir, exist_ok=True)

    license_file = os.path.join(target_apex_dir, "license.json")

    payload = {
        "key": key if key else None,
        "tier": tier,
        "status": "activated" if key else "unactivated",
        "installed_by": "Calamares Installer",
        "features": [
            f"tier:{tier.lower()}",
            "standard-desktop",
        ]
    }

    token = {
        "payload": payload,
        "signature": "installer_provisioned",
    }

    try:
        with open(license_file, "w", encoding="utf-8") as f:
            json.dump(token, f, indent=2)
        os.chmod(license_file, 0o644)
    except Exception as e:
        return (f"Failed writing license file: {e}", 1)

    return None

