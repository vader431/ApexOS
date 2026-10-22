# Apex OS Server - Container Engine & Tooling Snippet
# Path: kickstarts/snippets/server-containers.ks

%packages
podman
buildah
skopeo
crun
netavark
aardvark-dns
containernetworking-plugins
container-selinux
conmon
slirp4netns
%end

%post --erroronfail
echo "=== Configuring Container Runtime Stack ==="

# Ensure registries configuration directory exists
mkdir -p /etc/containers

# Configure preferred container registries
cat > /etc/containers/registries.conf << 'EOF'
unqualified-search-registries = ["docker.io", "quay.io", "registry.fedoraproject.org"]

[[registry]]
prefix = "docker.io"
location = "docker.io"

[[registry]]
prefix = "quay.io"
location = "quay.io"

[[registry]]
prefix = "registry.fedoraproject.org"
location = "registry.fedoraproject.org"
EOF

chmod 644 /etc/containers/registries.conf

# Enable lingering for unprivileged users if needed for background rootless containers
# mkdir -p /var/lib/systemd/linger

echo "Container runtime stack configured successfully."
%end
