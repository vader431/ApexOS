"""Apex Activation Server Database Engine (SQLite with WAL mode)."""

import os
import sqlite3
import time
from typing import Dict, Any, List, Optional, Tuple

DB_PATH = os.environ.get("APEX_DB_PATH", os.path.join(os.path.dirname(__file__), "apex_licenses.db"))


def get_db_connection() -> sqlite3.Connection:
    """Get a SQLite connection configured with WAL journal mode and row dict factory."""
    conn = sqlite3.connect(DB_PATH)
    conn.row_factory = sqlite3.Row
    conn.execute("PRAGMA journal_mode = WAL")
    conn.execute("PRAGMA synchronous = NORMAL")
    conn.execute("PRAGMA foreign_keys = ON")
    return conn


def init_db(seed_bytes: Optional[bytes] = None, pub_bytes: Optional[bytes] = None) -> Tuple[bytes, bytes]:
    """Initialize database tables and ensure server Ed25519 keypair exists."""
    os.makedirs(os.path.dirname(os.path.abspath(DB_PATH)), exist_ok=True)
    conn = get_db_connection()
    with conn:
        conn.executescript("""
            CREATE TABLE IF NOT EXISTS server_settings (
                key TEXT PRIMARY KEY,
                value TEXT NOT NULL
            );

            CREATE TABLE IF NOT EXISTS licenses (
                key TEXT PRIMARY KEY,
                tier TEXT NOT NULL,
                max_activations INTEGER NOT NULL DEFAULT 3,
                is_active INTEGER NOT NULL DEFAULT 1,
                notes TEXT DEFAULT '',
                created_at INTEGER NOT NULL
            );

            CREATE TABLE IF NOT EXISTS activations (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                key TEXT NOT NULL,
                machine_id TEXT NOT NULL,
                hostname TEXT DEFAULT '',
                os_distro TEXT DEFAULT '',
                ip_address TEXT DEFAULT '',
                activated_at INTEGER NOT NULL,
                last_seen INTEGER NOT NULL,
                FOREIGN KEY (key) REFERENCES licenses(key) ON DELETE CASCADE,
                UNIQUE(key, machine_id)
            );

            CREATE INDEX IF NOT EXISTS idx_activations_key ON activations(key);
            CREATE INDEX IF NOT EXISTS idx_activations_machine ON activations(machine_id);
        """)

    # Check or initialize server Ed25519 keypair
    cur = conn.cursor()
    cur.execute("SELECT value FROM server_settings WHERE key = 'ed25519_private_seed'")
    row = cur.fetchone()
    if row:
        private_seed = bytes.fromhex(row["value"])
        cur.execute("SELECT value FROM server_settings WHERE key = 'ed25519_public_key'")
        public_key = bytes.fromhex(cur.fetchone()["value"])
    else:
        # Import crypto to generate new keypair if not passed
        import sys
        sys_path = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
        pkg_path = os.path.join(sys_path, "packages", "apex-licensing")
        if pkg_path not in sys.path:
            sys.path.insert(0, pkg_path)
        from core.crypto import generate_keypair
        
        private_seed, public_key = generate_keypair()
        with conn:
            conn.execute("INSERT INTO server_settings (key, value) VALUES ('ed25519_private_seed', ?)", (private_seed.hex(),))
            conn.execute("INSERT INTO server_settings (key, value) VALUES ('ed25519_public_key', ?)", (public_key.hex(),))

    conn.close()
    return private_seed, public_key

