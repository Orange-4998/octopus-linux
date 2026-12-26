# ==========================================
# 0A. BUILD STAGE: HYPRFM (Qt6 / QML / C++)
# ==========================================
FROM quay.io/fedora/fedora-bootc:44 AS hyprfm-builder

RUN dnf -y install \
    git \
    cmake \
    ninja-build \
    gcc-c++ \
    pkgconfig \
    glib2-devel \
    qt6-qtbase-devel \
    qt6-qtdeclarative-devel \
    qt6-qtsvg-devel \
    qt6-qtmultimedia-devel \
    qt6-qtwayland-devel \
    && dnf clean all

RUN git clone --depth 1 --recursive https://github.com/soyeb-jim285/hyprfm.git /src/hyprfm && \
    cd /src/hyprfm && \
    cmake -B build -G Ninja \
        -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_INSTALL_PREFIX=/usr \
        -DBUILD_TESTING=OFF && \
    cmake --build build -j"$(nproc)" && \
    DESTDIR=/out cmake --install build

# ==========================================
# 0B. BUILD STAGE: OVERSKRIDE (Rust / GTK4)
# ==========================================
FROM quay.io/fedora/fedora-bootc:44 AS overskride-builder

RUN dnf -y install \
    git \
    meson \
    ninja-build \
    rust \
    cargo \
    gcc \
    pkgconfig \
    glib2-devel \
    gtk4-devel \
    libadwaita-devel \
    pulseaudio-libs-devel \
    dbus-devel \
    blueprint-compiler \
    desktop-file-utils \
    && dnf clean all

RUN git clone --depth 1 https://github.com/kaii-lb/overskride.git /src/overskride && \
    cd /src/overskride && \
    meson setup build --prefix=/usr --buildtype=release && \
    meson compile -C build && \
    DESTDIR=/out meson install -C build

# ==========================================
# 0C. BUILD STAGE: HANDWRITING-INPUT (Rust / egui / wgpu)
# ==========================================
FROM quay.io/fedora/fedora-bootc:44 AS handwriting-input-builder

RUN dnf -y install \
    git \
    rust \
    cargo \
    gcc \
    pkgconfig \
    wayland-devel \
    libxkbcommon-devel \
    fontconfig-devel \
    vulkan-loader-devel \
    openssl-devel \
    && dnf clean all

RUN git clone --depth 1 https://github.com/C10udburst/handwriting-input.git /src/handwriting-input && \
    cd /src/handwriting-input && \
    CARGO_HOME=/tmp/cargo cargo build --release && \
    install -Dm755 target/release/handwriting-input /out/usr/bin/handwriting-input

# ==========================================
# 1. BASE IMAGE
# ==========================================
FROM quay.io/fedora/fedora-bootc:44

# Define the user's OSNAME (defaults to octopus if not overridden)
ARG OSNAME=octopus

# ==========================================
# 2. HYPRLAND, NATIVE HARDENING & SYSTEM CORE
# ==========================================
# 1. Install native DNF5 plugins to unlock repository management.
# 2. Feed the official upstream Fedora 44 and updates repo configuration files directly to DNF5.
# 3. Layer strictly authorized user-space utilities and let DNF resolve the deep graphical dependencies.

RUN dnf -y install 'dnf5-command(copr)'

RUN dnf -y copr enable lionheartp/Hyprland

RUN dnf clean all

RUN dnf -y install \
    # useradd
    shadow-utils \
    # Nvidia driver
    libva-nvidia-driver \
    egl-wayland \

    # Important LARPing
    fastfetch \
    systemd-ukify \
    
    # Sound
    pipewire \
    wireplumber \
    rtkit \
    alsa-utils


RUN dnf -y install \
    # Core Network Management
    NetworkManager \
    NetworkManager-wifi \
    wpa_supplicant \
    # Wireless Hardware Firmware
    iwlwifi-mvm-firmware \
    iwlwifi-dvm-firmware \
    iwlwifi-mld-firmware \
    realtek-firmware \
    atheros-firmware \
    brcmfmac-firmware \
    # Audio/Mic drivers
    alsa-sof-firmware \
    alsa-ucm \
    linux-firmware \

    # System necessities
    git \
    neovim \
    emacs-nox \
    fdisk \
    testdisk \
    ranger \
    w3m \

    # Temporary stuff
    xournalpp \
    firefox \
    wl-clipboard \
    
    # Virtualization
    qemu-kvm \
    libvirt \
    virt-install \
    virt-manager \
    distrobox \

    bluez \
    blueman \
    wiremix \
    
    # Compositor & UI Shell
    hyprland \
    hyprshot \
    rofi \
    chezmoi \
    kitty \
    foot \
    waybar \
    quickshell \
    fish \
    ansible-core \
    clevis \
    clevis-dracut \
    cryptsetup

# fonts
RUN dnf install -y \
    fontconfig \
    # Official Fedora Metapackages (No wildcards)
    default-fonts-core \
    default-fonts-core-math \
    # Web Math Rendering (Desmos, MathJax, LaTeX)
    mathjax-math-fonts \
    stix-fonts \
    # Standard TeX / Computer Modern Fonts
    texlive-cm \
    texlive-cm-super \
    texlive-lm \
    texlive-latex-fonts \
    gnu-free-sans-fonts \
    gnu-free-serif-fonts \
    gnu-free-mono-fonts \
    urw-base35-fonts && \
    fc-cache -fv

# ========================================
# 2.1. INSTALLING OPEN SOURCE DRIVERS
# ========================================

# Pull kernel 7.3.7-200.fc44 from updates-testing for ELAN2514 IRQ fix
RUN dnf -y install --enablerepo=updates-testing \
    kernel kernel-core kernel-modules kernel-modules-core kernel-modules-extra \
    kernel-devel kernel-devel-matched kernel-headers && \
    dnf clean all

# --- PURE OPEN SOURCE NVIDIA STACK (MESA + NVK + OPEN KERNEL) ---
# Target: bootc bare metal (Turing architectures and newer)

# 1. Install standard open source graphics libraries and tools
# This pulls in NVK, Zink, and the native VA-API translation layers via Mesa
RUN dnf install -y \
    # mesa-vulkan-drivers \
    # mesa-va-drivers \
    # mesa-dri-drivers \
    vulkan-loader \
    kernel-devel-matched \
    kernel-headers \
    && dnf clean all

# 2. Add the out-of-tree open-source kernel driver modules
# (Note: For RHEL/Fedora streams transitioning to the modern 'Nova' Rust driver, 
# akmod-nvidia-open remains the bridge for compiling the open kernel modules)
RUN dnf install -y \
    https://mirrors.rpmfusion.org/nonfree/fedora/rpmfusion-nonfree-release-$(rpm -E %fedora).noarch.rpm \
    && dnf install -y \
    # Proprietary Shitware
    xorg-x11-drv-nvidia \
    xorg-x11-drv-nvidia-cuda \
    xorg-x11-drv-nvidia-power \
    libva-nvidia-driver \
    # OG Open Drivers
    akmod-nvidia-open \
    nvidia-gpu-firmware \
    xdg-desktop-portal-hyprland \
    && dnf clean all

# Enable the shitware
RUN systemctl enable nvidia-suspend.service nvidia-hibernate.service nvidia-resume.service || true

# ========================================
# 2.2. PREPARING MOK KEYS & MODPROBE CONFIGS
# ========================================
RUN mkdir -p /etc/pki/akmods/private /etc/pki/akmods/certs /usr/share/octopus

# Install the public key where akmods expects it, plus a copy for mokutil
COPY public_key.der /etc/pki/akmods/certs/public_key.der
RUN cp /etc/pki/akmods/certs/public_key.der /usr/share/octopus/octopus-mok.der

# Create modprobe blacklists BEFORE rebuilding initramfs
RUN echo -e "blacklist nouveau\noptions nouveau modeset=0" > /etc/modprobe.d/blacklist-nouveau.conf && \
    echo "options nvidia-drm modeset=1" > /etc/modprobe.d/nvidia.conf && \
    echo "options nvidia NVreg_PreserveVideoMemoryAllocations=1" > /etc/modprobe.d/nvidia-power.conf && \
    echo "options nvidia_drm fbdev=1" >> /etc/modprobe.d/nvidia-power.conf

# ==========================================
# 2.3. COMPILING & SIGNING NVIDIA + ELAN2514 MODULES
# ==========================================
RUN --mount=type=secret,id=mok_key,target=/etc/pki/akmods/private/private_key.priv,mode=0444 \
    KVER=$(ls -1 /usr/lib/modules | tail -n 1) && \
    (akmods --force --kernels "$KVER" || { tail -n 60 /var/cache/akmods/nvidia*/*.failed.log; exit 1; }) && \
    modinfo -F sig_key "/usr/lib/modules/$KVER/extra/nvidia/nvidia.ko.xz" | grep -q . && \
    git clone --depth 1 https://github.com/BitSlice32/hp-elan2514-pen-fix-cachy-k7.2.git /tmp/elan-fix && \
    sed -i 's/0x4428/0x43ef/g' /tmp/elan-fix/i2c-hid-core.c && \
    grep -rn "0x43ef" /tmp/elan-fix/i2c-hid-core.c && \
    make -C "/lib/modules/${KVER}/build" M=/tmp/elan-fix modules && \
    /usr/src/kernels/${KVER}/scripts/sign-file sha256 \
        /etc/pki/akmods/private/private_key.priv \
        /etc/pki/akmods/certs/public_key.der \
        /tmp/elan-fix/i2c-hid.ko && \
    /usr/src/kernels/${KVER}/scripts/sign-file sha256 \
        /etc/pki/akmods/private/private_key.priv \
        /etc/pki/akmods/certs/public_key.der \
        /tmp/elan-fix/i2c-hid-acpi.ko && \
    mkdir -p "/usr/lib/modules/${KVER}/updates" && \
    cp /tmp/elan-fix/i2c-hid.ko /tmp/elan-fix/i2c-hid-acpi.ko "/usr/lib/modules/${KVER}/updates/" && \
    rm -rf /tmp/elan-fix && \
    depmod -a "$KVER" && \
    dracut --no-hostonly --kver "$KVER" --reproducible --zstd -v --add ostree -f "/usr/lib/modules/$KVER/initramfs.img"

# ==========================================
# 2.4. ENSURING NVIDIA WORKS WITH HYPRLAND
# ==========================================
# Allow GUI apps and Wayland shader compilation without SELinux execmem blocks
RUN setsebool -P selinuxuser_execmem 1 || true

# Kernel Arguments & Bootc Hooks
RUN mkdir -p /usr/lib/bootc/kargs.d && \
    echo 'kargs = ["nvidia-drm.modeset=1", "nvidia-drm.fbdev=1", "rd.driver.blacklist=nouveau", "modprobe.blacklist=nouveau"]' > /usr/lib/bootc/kargs.d/nvidia.toml

# Environment Variables for System-Wide Wayland Optimization
RUN echo "GBM_BACKEND=nvidia-drm" >> /etc/environment && \
    echo "__GLX_VENDOR_LIBRARY_NAME=nvidia" >> /etc/environment && \
    echo "ENABLE_VKB_LAYERS=1" >> /etc/environment && \
    echo "NVD_BACKEND=direct" >> /etc/environment && \
    echo "LIBVA_DRIVER_NAME=nvidia" >> /etc/environment && \
    echo "ELECTRON_OZONE_PLATFORM_HINT=auto" >> /etc/environment

# ==========================================
# 2.5. SOURCE-COMPILED APPS (HYPRFM & OVERSKRIDE)
# ==========================================
# Install only runtime libraries (no compilers or -devel headers in the final OS)
RUN dnf -y install \
    # HyprFM runtime
    qt6-qtbase \
    qt6-qtdeclarative \
    qt6-qtsvg \
    qt6-qtmultimedia \
    qt6-qtwayland \
    udisks2 \
    gvfs \
    # Overskride runtime
    gtk4 \
    libadwaita \
    pulseaudio-libs \
    bluez-obexd \
    && dnf clean all

# Copy compiled binaries, themes, desktop files, icons, and schemas
COPY --from=hyprfm-builder /out/usr /usr
COPY --from=overskride-builder /out/usr /usr
COPY --from=handwriting-input-builder /out/usr /usr

# Compile GSettings schemas for Overskride and enable Bluetooth daemon
RUN glib-compile-schemas /usr/share/glib-2.0/schemas && \
    update-desktop-database /usr/share/applications || true && \
    systemctl enable bluetooth.service

# ==========================================
# 3. USER SETUP
# ==========================================
# make data partition
RUN mkdir /data

# let's hope the user changes their password from the default
RUN useradd -m -d /var/home/human -s /usr/bin/fish -G wheel,libvirt -u 1000 human && \
    echo "human:octopus" | chpasswd

# Establish mounting layout directories before assigning immutable policies
RUN mkdir -p /var/data && \
    chown human:human /var/data && \
    chmod 755 /var/home && \
    chmod 700 /var/data

# Allocate rootless container UID/GID mapping ranges
RUN echo "human:100000:65536" >> /etc/subuid && \
    echo "human:100000:65536" >> /etc/subgid

# ==========================================
# 5. SYSTEM FISH SHELL ENTRY HOOK
# ==========================================
# This directory is parsed by Fish on startup regardless of what is inside /home.
COPY octopus-init.fish /usr/share/fish/vendor_conf.d/octopus-init.fish
RUN chmod 644 /usr/share/fish/vendor_conf.d/octopus-init.fish

# ==========================================
# 6. ADVANCED KERNEL HARDENING VIA KARGS
# ==========================================
# Baked directly into a single, cohesive line inside the bootc kargs registry.
RUN mkdir -p /usr/lib/bootc/kargs.d && \
    echo 'kargs = ["init_on_alloc=1", "init_on_free=1", "page_alloc.shuffle=1", "slab_nomerge", "vsyscall=none", "randomize_kstack_offset=on", "intel_iommu=on", "amd_iommu=on", "iommu=strict", "efi=disable_early_pci_dma", "lockdown=integrity"]' > /usr/lib/bootc/kargs.d/00-octopus-hardening.toml

# ==========================================
# 7. AUTOMATED SYSTEMD-BOOT & UKI PROFILES
# ==========================================
# 1. Enforce systemd-boot as the native system engine (bypassing GRUB entirely)
RUN mkdir -p /usr/lib/bootc/install.d && \
    echo '[install]' > /usr/lib/bootc/install.d/00-octopus.toml && \
    echo 'bootloader = "systemd-boot"' >> /usr/lib/bootc/install.d/00-octopus.toml

# 2. Instruct the image constructor to package everything into a single, cohesive UKI blob
# This combines the hardened kernel, your advanced kargs, and the initramfs components.
RUN mkdir -p /etc/kernel && \
    echo "layout=uki" > /etc/kernel/install.conf
