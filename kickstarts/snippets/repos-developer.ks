# Apex OS - Developer Third-Party Repositories Snippet
# Path: kickstarts/snippets/repos-developer.ks

# Microsoft Visual Studio Code
repo --name=code --baseurl=https://packages.microsoft.com/yumrepos/vscode --nogpgcheck=0

# Google Chrome
repo --name=google-chrome --baseurl=https://dl.google.com/linux/chrome/rpm/stable/x86_64 --nogpgcheck=0

# Microsoft Production Repo (for PowerShell on Linux)
repo --name=packages-microsoft-com-prod --baseurl=https://packages.microsoft.com/rhel/9/prod/ --nogpgcheck=0
