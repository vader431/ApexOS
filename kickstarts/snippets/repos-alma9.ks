# Apex OS - AlmaLinux 9 Repository Definitions Snippet
# Path: kickstarts/snippets/repos-alma9.ks

url --url=https://repo.almalinux.org/almalinux/9/BaseOS/$basearch/os/
repo --name=baseos --baseurl=https://repo.almalinux.org/almalinux/9/BaseOS/$basearch/os/
repo --name=appstream --baseurl=https://repo.almalinux.org/almalinux/9/AppStream/$basearch/os/
repo --name=crb --baseurl=https://repo.almalinux.org/almalinux/9/CRB/$basearch/os/
repo --name=epel --metalink=https://mirrors.fedoraproject.org/metalink?repo=epel-9&arch=$basearch

# Local Apex Extras Repository (Optional)
# repo --name=apex-extras-el9 --baseurl=http://127.0.0.1/Extras/el9/$basearch --cost=100
