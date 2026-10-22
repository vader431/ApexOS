# Apex OS - ZRAM Swap Memory Optimization Snippet
# Path: kickstarts/snippets/zram-swap.ks

%packages
zram-generator
zram-generator-defaults
%end

%post --erroronfail
echo "=== Configuring Apex OS ZRAM Swap Defaults ==="

mkdir -p /etc/systemd/zram-generator.conf.d
cat > /etc/systemd/zram-generator.conf.d/10-apex-zram.conf << 'EOF'
# Apex OS Dynamic ZRAM Swap Configuration
# Allocates up to 100% of RAM (max 8GB) with zstd compression to eliminate live OOMs.
[zram0]
zram-size = min(ram, 8192)
compression-algorithm = zstd
swap-priority = 100
fs-type = swap
EOF
chmod 644 /etc/systemd/zram-generator.conf.d/10-apex-zram.conf

echo "ZRAM swap configuration successfully applied."
%end
