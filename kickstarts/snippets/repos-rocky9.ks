# Apex OS - Rocky Linux 9 Repository Definitions Snippet
# Path: kickstarts/snippets/repos-rocky9.ks

url --url=https://dl.rockylinux.org/pub/rocky/9/BaseOS/$basearch/os/
repo --name=baseos --baseurl=https://dl.rockylinux.org/pub/rocky/9/BaseOS/$basearch/os/
repo --name=appstream --baseurl=https://dl.rockylinux.org/pub/rocky/9/AppStream/$basearch/os/
repo --name=crb --baseurl=https://dl.rockylinux.org/pub/rocky/9/CRB/$basearch/os/
repo --name=epel --metalink=https://mirrors.fedoraproject.org/metalink?repo=epel-9&arch=$basearch

# Local Apex Extras Repository (Optional)
# repo --name=apex-extras-el9 --baseurl=http://127.0.0.1/Extras/el9/$basearch --cost=100
