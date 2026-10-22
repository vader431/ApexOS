# Apex OS Live - Ephemeral Live ISO Storage Layout Snippet
# Target: All Live Desktop Spins (livemedia-creator squashfs)
# Path: kickstarts/snippets/storage-live.ks

# Live Media Partitioning (Root on SquashFS)
bootloader --location=none
zerombr
clearpart --all
part / --size=8192 --fstype="ext4"
