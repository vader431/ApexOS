"""Apex OS Product Key View Module for Calamares Installer.

Provides an aesthetic installer step allowing users to enter an Apex OS product key,
select the Free Community edition, or view an offline challenge code.
"""

import sys
import os

try:
    import libcalamares
    from libcalamares.ui import ViewStep
except ImportError:
    # Dummy placeholder for non-Calamares environment / standalone testing
    class DummyGS:
        def __init__(self):
            self.data = {}
        def insert(self, k, v):
            self.data[k] = v
        def value(self, k):
            return self.data.get(k)
    class libcalamares:
        globalstorage = DummyGS()
    class ViewStep:
        pass

# Import PyQt5 or PyQt6
try:
    from PyQt6.QtWidgets import (
        QWidget, QVBoxLayout, QHBoxLayout, QLabel, QLineEdit,
        QRadioButton, QButtonGroup, QFrame, QPushButton
    )
    from PyQt6.QtCore import Qt, pyqtSignal
    from PyQt6.QtGui import QFont
except ImportError:
    from PyQt5.QtWidgets import (
        QWidget, QVBoxLayout, QHBoxLayout, QLabel, QLineEdit,
        QRadioButton, QButtonGroup, QFrame, QPushButton
    )
    from PyQt5.QtCore import Qt, pyqtSignal
    from PyQt5.QtGui import QFont

# Import apex-licensing validation
try:
    from apex_licensing.core.keys import verify_key_format, normalize_input
    from apex_licensing.core.fingerprint import get_machine_fingerprint, create_offline_challenge
except ImportError:
    # Fallback inline validation if package not yet installed in live environment
    def normalize_input(s):
        return s.strip().upper()
    def verify_key_format(k):
        clean = normalize_input(k)
        if clean.startswith("APEX-") and len(clean.split("-")) == 5:
            return True, "Valid format", {"tier": clean.split("-")[1], "key": clean}
        return False, "Invalid key format", {}
    def get_machine_fingerprint():
        return "hw_installer_node"
    def create_offline_challenge(k, h):
        return f"REQ-TEST-{k[-4:]}-{h[-4:]}"


class ProductKeyWidget(QWidget):
    """Calamares UI Widget for Apex OS Licensing."""

    def __init__(self, parent=None):
        super().__init__(parent)
        self.init_ui()

    def init_ui(self):
        layout = QVBoxLayout(self)
        layout.setContentsMargins(30, 20, 30, 20)
        layout.setSpacing(15)

        # Header Title
        title = QLabel("Apex OS Licensing & Edition Setup")
        title_font = QFont()
        title_font.setPointSize(16)
        title_font.setBold(True)
        title.setFont(title_font)
        title.setStyleSheet("color: #00d2ff;")
        layout.addWidget(title)

        subtitle = QLabel(
            "Choose your installation edition. You can enter an Apex Pro product key now "
            "to unlock enterprise capabilities, or install the Free Community Edition."
        )
        subtitle.setWordWrap(True)
        subtitle.setStyleSheet("color: #a0aec0; margin-bottom: 10px;")
        layout.addWidget(subtitle)

        # Radio Options Group
        self.btn_group = QButtonGroup(self)

        self.radio_community = QRadioButton("Install Apex OS Community Edition (Free & Open-Source)")
        self.radio_community.setChecked(True)
        self.radio_community.setStyleSheet("font-size: 13px; font-weight: bold; color: #e2e8f0;")
        self.btn_group.addButton(self.radio_community, 1)
        layout.addWidget(self.radio_community)

        comm_desc = QLabel("  Includes standard desktop, open-source drivers, and full system utilities. No key required.")
        comm_desc.setStyleSheet("color: #718096; font-size: 11px; margin-bottom: 10px;")
        layout.addWidget(comm_desc)

        self.radio_key = QRadioButton("Enter Apex OS Product Key (Unlock Pro / Creator / Enterprise)")
        self.radio_key.setStyleSheet("font-size: 13px; font-weight: bold; color: #e2e8f0;")
        self.btn_group.addButton(self.radio_key, 2)
        layout.addWidget(self.radio_key)

        # Key Input Card
        self.key_card = QFrame(self)
        self.key_card.setStyleSheet("background: rgba(255, 255, 255, 0.04); border-radius: 8px; padding: 10px;")
        card_layout = QVBoxLayout(self.key_card)

        self.key_input = QLineEdit()
        self.key_input.setPlaceholderText("APEX-PRO-XXXX-XXXX-XXX")
        self.key_input.setStyleSheet(
            "font-family: monospace; font-size: 14px; padding: 8px; border: 1px solid #4a5568; "
            "border-radius: 6px; background: #1a202c; color: #edf2f7;"
        )
        self.key_input.textChanged.connect(self.on_key_changed)
        card_layout.addWidget(self.key_input)

        self.status_label = QLabel("Enter your 23-character product key.")
        self.status_label.setStyleSheet("color: #a0aec0; font-size: 11px;")
        card_layout.addWidget(self.status_label)

        layout.addWidget(self.key_card)

        # Offline Challenge Radio Option
        self.radio_offline = QRadioButton("Air-Gapped / Offline Machine Activation")
        self.radio_offline.setStyleSheet("font-size: 12px; color: #cbd5e0;")
        self.btn_group.addButton(self.radio_offline, 3)
        layout.addWidget(self.radio_offline)

        self.btn_group.buttonClicked.connect(self.on_mode_changed)

        layout.addStretch()

        # Initial state
        self.on_mode_changed()

    def on_mode_changed(self):
        if self.radio_key.isChecked():
            self.key_card.setEnabled(True)
            self.key_input.setFocus()
            self.on_key_changed(self.key_input.text())
        elif self.radio_community.isChecked():
            self.key_card.setEnabled(False)
            self.status_label.setText("Community edition selected. No product key needed.")
            self.status_label.setStyleSheet("color: #48bb78; font-size: 11px;")
            libcalamares.globalstorage.insert("apex_product_key", "")
            libcalamares.globalstorage.insert("apex_tier", "COMMUNITY")
        elif self.radio_offline.isChecked():
            self.key_card.setEnabled(True)
            hwid = get_machine_fingerprint()
            self.status_label.setText(f"Machine ID: {hwid} - Offline request code will be saved.")
            self.status_label.setStyleSheet("color: #ecc94b; font-size: 11px;")

    def on_key_changed(self, text):
        if not self.radio_key.isChecked():
            return
        clean = normalize_input(text)
        if not clean:
            self.status_label.setText("Enter your product key.")
            self.status_label.setStyleSheet("color: #a0aec0; font-size: 11px;")
            return

        valid, msg, info = verify_key_format(clean)
        if valid:
            tier = info.get("tier", "PRO")
            self.status_label.setText(f"[OK] Valid {tier.capitalize()} Product Key recognized!")
            self.status_label.setStyleSheet("color: #48bb78; font-weight: bold; font-size: 11px;")
            libcalamares.globalstorage.insert("apex_product_key", clean)
            libcalamares.globalstorage.insert("apex_tier", tier)
        else:
            self.status_label.setText(f"[!] {msg}")
            self.status_label.setStyleSheet("color: #f56565; font-size: 11px;")
            libcalamares.globalstorage.insert("apex_product_key", "")
            libcalamares.globalstorage.insert("apex_tier", "COMMUNITY")


class ProductKeyView(ViewStep):
    """Calamares ViewStep wrapper."""

    def __init__(self, parent=None):
        super().__init__(parent)
        self.widget = ProductKeyWidget()

    def widget(self):
        return self.widget

    def isNextEnabled(self):
        return True

    def isBackEnabled(self):
        return True


def create_widget():
    return ProductKeyWidget()

