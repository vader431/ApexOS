"""Apex OS Hardware Fingerprinting & Machine Identification.

Generates a privacy-respecting, reproducible hardware fingerprint string
based on system immutable IDs. Resilient against minor peripheral changes
(USB devices, RAM upgrades, drive additions).
"""

import hashlib
import os
import platform
import subprocess
from typing import Dict, Any


def _read_sysfs(path: str) -> str:
    """Safely read a sysfs or proc file."""
    try:
        if os.path.exists(path):
            with open(path, "r", encoding="utf-8", errors="ignore") as f:
                val = f.read().strip()
                # Ignore common virtualizer dummy serials
                if val and val.lower() not in {"none", "to be filled by o.e.m.", "default string", "00000000"}:
                    return val
    except Exception:
        pass
    return ""


def get_hardware_identifiers() -> Dict[str, str]:
    """Gather raw hardware identifiers from the host platform."""
    ids: Dict[str, str] = {}
    system = platform.system()

    if system == "Linux":
        ids["product_uuid"] = _read_sysfs("/sys/class/dmi/id/product_uuid")
        ids["board_serial"] = _read_sysfs("/sys/class/dmi/id/board_serial")
        ids["chassis_serial"] = _read_sysfs("/sys/class/dmi/id/chassis_serial")
        ids["machine_id"] = _read_sysfs("/etc/machine-id") or _read_sysfs("/var/lib/dbus/machine-id")
        
        # Read CPU model
        try:
            with open("/proc/cpuinfo", "r", encoding="utf-8", errors="ignore") as f:
                for line in f:
                    if "model name" in line:
                        ids["cpu_model"] = line.split(":", 1)[1].strip()
                        break
        except Exception:
            pass

    elif system == "Windows":
        # Safe fallback for Windows development/testing
        try:
            # Query machine GUID from Windows registry
            import winreg
            key = winreg.OpenKey(winreg.HKEY_LOCAL_MACHINE, r"SOFTWARE\Microsoft\Cryptography")
            guid, _ = winreg.QueryValueEx(key, "MachineGuid")
            ids["machine_id"] = str(guid).strip()
        except Exception:
            ids["machine_id"] = platform.node()
        ids["cpu_model"] = platform.processor()

    else:
        ids["machine_id"] = platform.node()

    # Always ensure hostname/node is recorded
    ids["node"] = platform.node()
    ids["arch"] = platform.machine()
    return ids


def get_machine_fingerprint() -> str:
    """Generate a stable 16-character hardware identifier string: hw_<16_hex_chars>."""
    raw = get_hardware_identifiers()
    
    # Prioritize product_uuid, then machine_id, then node
    primary = raw.get("product_uuid") or raw.get("machine_id") or raw.get("node") or "apex-host"
    secondary = raw.get("board_serial") or raw.get("cpu_model") or "cpu-generic"

    salt = b"APEX_OS_HARDWARE_FINGERPRINT_V1"
    h = hashlib.sha256(salt)
    h.update(primary.strip().lower().encode("utf-8"))
    h.update(secondary.strip().lower().encode("utf-8"))
    digest = h.hexdigest()
    
    return f"hw_{digest[:16]}"


def create_offline_challenge(product_key: str, hwid: str) -> str:
    """Create a compact challenge string for air-gapped machine activation.
    
    Format: REQ-<CHECKSUM>-<KEY_SN>-<HWID_SHORT>
    """
    clean_key = product_key.replace("-", "").upper()
    hw_short = hwid.replace("hw_", "").upper()[:8]
    
    data = f"{clean_key}:{hw_short}".encode("utf-8")
    sig = hashlib.sha256(b"APEX_CHALLENGE:" + data).hexdigest()[:4].upper()
    return f"REQ-{sig}-{clean_key[-8:]}-{hw_short}"

