# Apex OS - Generative AI Base Runtime & Build Toolchain Snippet
# Path: kickstarts/snippets/ai-base-packages.ks

%packages
# Python Core & Virtual Environment Stack
python3
python3-devel
python3-pip
python3-wheel
python3-virtualenv

# C/C++ Compilation & Build Toolchain (for PyTorch extensions, FlashAttention, InsightFace)
gcc
gcc-c++
clang
cmake
make
ninja-build
git
git-lfs

# Graphics, Vision, Media & Compute Libraries
mesa-libGL
mesa-libGLU
mesa-libGL-devel
mesa-vulkan-drivers
vulkan-loader
vulkan-headers
libX11-devel
ffmpeg
ffmpeg-devel
libjpeg-turbo-devel
libpng-devel

# Hardware Detection & GPU Monitoring Diagnostics
pciutils
usbutils
lshw
nvtop
%end
