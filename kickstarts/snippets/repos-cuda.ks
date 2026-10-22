# Apex OS - NVIDIA Official CUDA Repository Snippet
# Path: kickstarts/snippets/repos-cuda.ks

# NVIDIA Official CUDA Network Repository (Fedora)
repo --name=cuda-fedora --baseurl=https://developer.download.nvidia.com/compute/cuda/repos/fedora39/x86_64/ --gpgcheck=1 --gpgkey=https://developer.download.nvidia.com/compute/cuda/repos/fedora39/x86_64/7fa2af80.pub

# NVIDIA Official CUDA Network Repository (EL9 Baseline Alternative for Apex Iron / Core)
# repo --name=cuda-rhel9 --baseurl=https://developer.download.nvidia.com/compute/cuda/repos/rhel9/x86_64/ --gpgcheck=1 --gpgkey=https://developer.download.nvidia.com/compute/cuda/repos/rhel9/x86_64/7fa2af80.pub
