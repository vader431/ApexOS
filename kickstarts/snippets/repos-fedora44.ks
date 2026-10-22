# Apex OS - Fedora 44 Repository Definitions Snippet
# Path: kickstarts/snippets/repos-fedora44.ks

# Official Fedora 44 Repositories
url --metalink=https://mirrors.fedoraproject.org/metalink?repo=fedora-44&arch=$basearch
repo --name=fedora --metalink=https://mirrors.fedoraproject.org/metalink?repo=fedora-44&arch=$basearch
repo --name=updates --metalink=https://mirrors.fedoraproject.org/metalink?repo=updates-released-f44&arch=$basearch

# RPM Fusion Free & Nonfree Repositories
repo --name=rpmfusion-free --metalink=https://mirrors.rpmfusion.org/metalink?repo=free-fedora-44&arch=$basearch
repo --name=rpmfusion-free-updates --metalink=https://mirrors.rpmfusion.org/metalink?repo=free-fedora-updates-released-44&arch=$basearch
repo --name=rpmfusion-nonfree --metalink=https://mirrors.rpmfusion.org/metalink?repo=nonfree-fedora-44&arch=$basearch
repo --name=rpmfusion-nonfree-updates --metalink=https://mirrors.rpmfusion.org/metalink?repo=nonfree-fedora-updates-released-44&arch=$basearch

# Local Apex Extras Repository (Fallback / Optional)
# repo --name=apex-extras --baseurl=http://127.0.0.1/Extras/fedora/44/$basearch --cost=100
