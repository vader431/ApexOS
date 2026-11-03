# Apex OS Cryptographic Licensing & Activation Architecture

This document provides a technical overview of the **Apex OS Activation System**, including the Ed25519 cryptographic token specification, server deployment, client CLI utilities, installer integration, and package gating methods.

---

## 1. Architecture Overview

```mermaid
flowchart TD
    subgraph Server ["Apex Activation Authority (FastAPI + SQLite WAL)"]
        A[Web Admin Dashboard] -->|Manage / Batch Generate| B[(License DB)]
        C[REST API Engine /api/v1] --> B
        C -->|Ed25519 Private Seed| D[Token Signer]
    end

    subgraph Client ["Client Machines & Installers"]
        E[Calamares Installer] -->|POST /api/v1/activate| C
        F[CLI: apex-activate] -->|POST /api/v1/activate| C
        G[First-Boot Wizard / Kickstart] -->|POST /api/v1/activate| C
        D -->|Signed License Token| E
        D -->|Signed License Token| F
        E -->|Writes| H["/etc/apex/license.json"]
        F -->|Writes| H
        H -->|Verify via Public Key| I[apex-license-status / Desktop Apps]
    end
```

The system is designed with four fundamental principles:
1. **Privacy-Respecting**: Machine fingerprints are hashed locally (`hw_<16_hex_chars>`). No personal information, MAC addresses, or raw serials are transmitted in the clear.
2. **Air-Gapped & Offline Verification**: Because the OS verifies signed tokens using an embedded public key (`/etc/apex/keys/license_pubkey.pem`), an activated system remains permanently valid without requiring constant internet access.
3. **Anti-Leak Seat Enforcement**: A single product key can be bound to a configurable number of devices (default: 3 seats), preventing unauthorized mass sharing online.
4. **Zero External C Dependencies on the Client**: The cryptographic verification uses a pure-Python RFC 8032 Ed25519 implementation, ensuring it works on any minimal live environment without compiling packages or installing pip wheels.

---

## 2. Product Key Specification

Product keys follow a clean, human-readable format designed to eliminate character confusion and detect typos immediately:

```text
APEX-<TIER>-<CHUNK1>-<CHUNK2>-<CHECKSUM>
```

- **Prefix**: Always `APEX`.
- **Tier**: `COMMUNITY`, `CREATOR`, `PRO`, `ENTERPRISE`, or `OEM`.
- **Serial**: Two 4-character blocks drawn from the **Crockford Base32** alphabet (`0123456789ABCDEFGHJKMNPQRSTVWXYZ`), omitting lookalikes `I`, `L`, `O`, `U`.
- **Checksum**: A 3-character polynomial checksum computed over the tier and serial payload, offering 32,768 distinct check states.
- **Example**: `APEX-PRO-7F2J-172B-F67`

### Character Normalization
The validation parser automatically normalizes common human typos:
- `I` and `L` $\rightarrow$ normalized to `1`
- `O` $\rightarrow$ normalized to `0`
- Hyphens and spaces are automatically stripped during comparison.

---

## 3. Hardware Fingerprinting (`hwid`)

Machine fingerprints are generated deterministically by `packages/apex-licensing/core/fingerprint.py`:
1. Reads immutable system DMI identifiers:
   - Linux: `/sys/class/dmi/id/product_uuid` (fallback: `/etc/machine-id` or `/var/lib/dbus/machine-id`).
   - Motherboard serial / Chassis serial.
   - CPU family / processor architecture.
2. Salts the payload with `APEX_OS_HARDWARE_FINGERPRINT_V1` and computes a SHA-256 hash.
3. Formats the output as a 19-character identifier: `hw_<16_hex_chars>` (e.g. `hw_253a745db395029c`).

*Hardware upgrades like swapping RAM, adding a secondary hard drive, or plugging in USB peripherals do not alter the system UUID or invalidate the license.*

---

## 4. Self-Hostable Activation Server (`services/activation-server/`)

The server is a lightweight, asynchronous Python service built on **FastAPI** with SQLite in Write-Ahead Logging (WAL) mode.

### Directory Structure
```
services/activation-server/
├── Dockerfile                  # Production container definition (~60MB)
├── docker-compose.yml          # Compose specification with persistent volume
├── database.py                 # SQLite WAL schema and keypair manager
├── main.py                     # FastAPI application entrypoint & lifespan
├── admin/
│   └── index.html              # Responsive Web Admin Dashboard
├── api/
│   └── v1.py                   # REST endpoints & schema validation
└── tests/
    └── test_api.py             # 100% automated integration test suite
```

### Deploying via Docker Compose
```bash
cd services/activation-server
docker compose up -d
```
The server will bind to port `8000` with data stored in the Docker volume `apex_license_data`.

### Web Admin Dashboard (`/admin`)
Accessing `http://localhost:8000/admin` provides an administrative console:
- **Live KPI Cards**: Active licenses, registered devices, tier breakdown, and Ed25519 status.
- **Batch Generator**: Create batches of 1 to 100 keys with custom tiers (`PRO`, `CREATOR`, `ENTERPRISE`), custom seat quotas (1 to 1000 devices), and customer reference notes.
- **Searchable Table**: Search by key, tier, or notes; view seat progress bars (`1 / 3`); copy keys to clipboard; or revoke compromised keys with 1 click.
- **Air-Gapped Challenge Resolver**: Enter an offline `REQ-...` challenge string to compute the matching `ACT-...` unlock code for users without internet.

---

## 5. REST API Reference (v1)

### `POST /api/v1/activate`
Activates a machine with a product key.
```json
// Request
{
  "key": "APEX-PRO-7F2J-172B-F67",
  "machine_id": "hw_253a745db395029c",
  "hostname": "apex-workstation",
  "os_distro": "Apex Edge 44"
}

// Response (200 OK)
{
  "status": "success",
  "message": "Apex Pro successfully activated",
  "tier": "PRO",
  "license_token": {
    "payload": {
      "key": "APEX-PRO-7F2J-172B-F67",
      "hwid": "hw_253a745db395029c",
      "tier": "PRO",
      "issued_at": 1730419200,
      "features": ["tier:pro", "kernel-performance-tuning", "multimedia-codecs-unlocked"]
    },
    "signature": "8f2a...64_bytes_hex..."
  }
}
```

### `POST /api/v1/verify`
Heartbeat check to verify key validity and update the `last_seen` timestamp.

### `POST /api/v1/deactivate`
Unbinds a device from a license, freeing up a seat so the user can transfer the key to a new computer.

### `POST /api/v1/offline-challenge`
Resolves air-gapped challenge strings:
- **Input**: `{"key": "APEX-PRO-...", "challenge": "REQ-01FC-J172BF67-253A745D"}`
- **Output**: `{"status": "success", "unlock_code": "ACT-7A9B-1C4E-8F2D-3E1A"}`

### `GET /api/v1/public-key`
Returns the server's Ed25519 public key in hexadecimal format.

---

## 6. OS Client Tooling

### `apex-activate`
```bash
# Online activation
sudo apex-activate --key APEX-PRO-7F2J-172B-F67

# Air-gapped offline challenge generation
sudo apex-activate --offline --key APEX-PRO-7F2J-172B-F67

# Apply offline unlock code received from the admin console
sudo apex-activate --apply-unlock ACT-XXXX-XXXX-XXXX-XXXX --key APEX-PRO-7F2J-172B-F67

# Release current device seat before decommissioning machine
sudo apex-activate --deactivate
```

### `apex-license-status`
Displays current license details and verifies the cryptographic signature:
```text
==================================================
             Apex OS Licensing Status             
==================================================
 Status:        ● ACTIVATED
 Edition:       Apex Pro
 Product Key:   APEX-PRO-7F2J-172B-F67
 Machine ID:    hw_253a745db395029c (MATCHED)
 Signature:     VALID (Ed25519)
 Features:      tier:pro, kernel-performance-tuning, codecs-unlocked
==================================================
```

---

## 7. Installer Integration

### Calamares (Arch, Debian, Ubuntu)
Apex OS injects two modular steps into Calamares:
1. **`productkey` View Step** (`usr/share/calamares/modules/productkey/`):
   - Added to `sequence -> show` right after `welcome`.
   - Offers radio selections: Free Community Edition (No Key), Enter Product Key (with live format validation), or Offline Challenge.
   - Stores selected tier and key in `globalstorage`.
2. **`applylicense` Job Step** (`usr/share/calamares/modules/applylicense/`):
   - Added to `sequence -> exec` right before bootloader installation.
   - Writes the license token directly to `${rootMountPoint}/etc/apex/license.json` on the newly partitioned target disk.

### Anaconda & Kickstart (Fedora, Rocky, AlmaLinux)
The snippet `kickstarts/snippets/license-support.ks` is included across all Workstation and Server profiles:
- Detects automated kernel boot arguments passed at boot: `inst.apex_key=APEX-PRO-...`
- Validates and activates the key during `%post` chroot execution.
- If no key was supplied, provisions a default Community Edition license file.

---

## 8. Package-Level License Gating

When developing premium or proprietary packages, you can choose from four enforcement patterns:

### Pattern A: Pre-Installation Check (`%pre` / `preinst`)
The package manager aborts the installation if the machine lacks a valid license:

**In an RPM `.spec` file:**
```spec
%pre
if ! apex-license-status --json 2>/dev/null | grep -q '"status": "activated"'; then
    echo "==========================================================" >&2
    echo "ERROR: This package requires an activated Apex OS license!" >&2
    echo "Please activate via: sudo apex-activate --key <YOUR_KEY>"   >&2
    echo "==========================================================" >&2
    exit 1
fi
```

**In a Debian `DEBIAN/preinst` script:**
```bash
#!/bin/sh
set -e
if ! apex-license-status --json 2>/dev/null | grep -q '"status": "activated"'; then
    echo "E: apex-pro-tools requires an active license. Aborting." >&2
    exit 1
fi
exit 0
```

### Pattern B: Authenticated Repositories (RHEL / Ubuntu Pro Style)
Place premium RPMs or DEBs in a token-gated repository. When a user runs `apex-activate`, the server issues a repository token written to `/etc/yum.repos.d/apex-pro.repo` or `/etc/apt/auth.conf.d/apex-pro.conf`. Only active subscribers can download or update the packages.

### Pattern C: Runtime Application Verification
Applications verify the signature on startup:
```python
from apex_licensing.core.crypto import verify_license_token

with open("/etc/apex/license.json") as f:
    token = json.load(f)
valid, msg, payload = verify_license_token(token, PUBLIC_KEY)
if not valid:
    show_evaluation_watermark()
```

