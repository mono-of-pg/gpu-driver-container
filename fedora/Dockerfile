#ARG FEDORA_VERSION=36

#FROM nvcr.io/nvidia/cuda:13.0.1-base-ubi9 as build
FROM nvcr.io/nvidia/cuda:13.1.0-base-ubi10 as build

ARG TARGETARCH

SHELL ["/bin/bash", "-c"]

RUN dnf config-manager --add-repo https://kitten.repo.almalinux.org/10-kitten/BaseOS/x86_64/os/ && dnf config-manager --add-repo https://kitten.repo.almalinux.org/10-kitten/AppStream/x86_64/os/ && rpm --import https://kitten.repo.almalinux.org/RPM-GPG-KEY-AlmaLinux-10 && dnf makecache
RUN dnf install -y git wget

ENV GOLANG_VERSION=1.23.12

# download appropriate binary based on the target architecture for multi-arch builds
RUN OS_ARCH=${TARGETARCH/x86_64/amd64} && OS_ARCH=${OS_ARCH/aarch64/arm64} && \
    curl https://dl.google.com/go/go${GOLANG_VERSION}.linux-${OS_ARCH}.tar.gz \
    | tar -C /usr/local -xz

ENV PATH /usr/local/go/bin:$PATH

WORKDIR /work

RUN git clone https://github.com/NVIDIA/gpu-driver-container driver && \
    cd driver/vgpu/src && \
    go build -o vgpu-util && \
    mv vgpu-util /work

#ARG FEDORA_VERSION=36

FROM quay.io/okd/scos-content@sha256:43d3a0980179847df84ef9272ed807718cd11411edca81c85ca77fd9d0b127c5
#FROM nvcr.io/nvidia/cuda:13.1.0-base-ubi10
#FROM almalinux:10-kitten
#FROM fedora:${FEDORA_VERSION}

ARG TARGETARCH
ENV TARGETARCH=$TARGETARCH

ARG KERNEL_TYPE
ENV KERNEL_TYPE=$KERNEL_TYPE

ARG HTTP_PROXY
ENV HTTP_PROXY=$HTTP_PROXY
ARG HTTPS_PROXY
ENV HTTPS_PROXY=$HTTPS_PROXY

SHELL ["/bin/bash", "-c"]

#ARG BASE_URL=http://us.download.nvidia.com/XFree86/Linux-x86_64
ARG BASE_URL=https://us.download.nvidia.com/tesla
ENV BASE_URL=${BASE_URL}
ARG DRIVER_VERSION
ENV DRIVER_VERSION=$DRIVER_VERSION

# Arg to indicate if driver type is either of passthrough/baremetal or vgpu
ARG DRIVER_TYPE=passthrough
ENV DRIVER_TYPE=$DRIVER_TYPE
ARG VGPU_LICENSE_SERVER_TYPE=NLS
ENV VGPU_LICENSE_SERVER_TYPE=$VGPU_LICENSE_SERVER_TYPE
# Enable vGPU version compability check by default
ARG DISABLE_VGPU_VERSION_CHECK=true
ENV DISABLE_VGPU_VERSION_CHECK=$DISABLE_VGPU_VERSION_CHECK
# Avoid dependency of container-toolkit for driver container
ENV NVIDIA_VISIBLE_DEVICES=void

# getopt etc.

# NOTE: The EL10 AlmaLinux '10-kitten' repo is intentionally NOT enabled in
# this EL9-based (SCOS) final stage. Mixing the moving EL10 10-kitten repo
# with the EL9 base triggers unresolvable dnf conflicts (gcc / libstdc++ /
# annobin EL9 vs EL10) as soon as upstream refreshes 10-kitten (build 17
# DockerBuildFailed). Every package installed in this stage (base tools +
# install.sh depinstall: gcc, make, curl, jq, cpio, ...) is an EL9 package,
# and kernel-devel / kernel-module RPMs are fetched at runtime by the
# nvidia-driver script via direct URLs with the GitHub fallback
# (mono-of-pg/gpu-driver-container fedora/rpm). No EL10 dnf repo is needed.
#RUN dnf config-manager --add-repo https://kitten.repo.almalinux.org/10-kitten/BaseOS/x86_64/os/ && dnf config-manager --add-repo https://kitten.repo.almalinux.org/10-kitten/AppStream/x86_64/os/ && rpm --import https://kitten.repo.almalinux.org/RPM-GPG-KEY-AlmaLinux-10 && dnf makecache

RUN dnf install -y util-linux 'dnf-command(download)' module-init-tools cpio

ADD install.sh /tmp/

RUN NVIDIA_GPGKEY_SUM=afbea87d3b979b3788ef34223aeeb323ade481128e2c133723ae99b8a51368bb && \
    OS_ARCH=${TARGETARCH/amd64/x86_64} && OS_ARCH=${OS_ARCH/arm64/sbsa} && \
    curl -fsSL "https://developer.download.nvidia.com/compute/cuda/repos/rhel10/$OS_ARCH/CDF6BA43.pub" | sed '/^Version/d' > /etc/pki/rpm-gpg/RPM-GPG-KEY-NVIDIA && \
    echo "$NVIDIA_GPGKEY_SUM  /etc/pki/rpm-gpg/RPM-GPG-KEY-NVIDIA" | sha256sum -c --strict -

RUN sh -x /tmp/install.sh depinstall && \
    curl -fsSL -o /usr/local/bin/donkey https://github.com/3XX0/donkey/releases/download/v1.1.0/donkey && \
    curl -fsSL -o /usr/local/bin/extract-vmlinux https://raw.githubusercontent.com/torvalds/linux/master/scripts/extract-vmlinux && \
    chmod +x /usr/local/bin/donkey /usr/local/bin/extract-vmlinux && \
    ln -s /sbin/ldconfig /sbin/ldconfig.real

ADD drivers drivers/

# Fetch the installer automatically for passthrough/baremetal types
RUN if [ "$DRIVER_TYPE" != "vgpu" ]; then \
    cd drivers && \
    DRIVER_ARCH=${TARGETARCH/amd64/x86_64} && DRIVER_ARCH=${DRIVER_ARCH/arm64/aarch64} && \
    curl -fSsl -O $BASE_URL/$DRIVER_VERSION/NVIDIA-Linux-$DRIVER_ARCH-$DRIVER_VERSION.run && \
    chmod +x  NVIDIA-Linux-$DRIVER_ARCH-$DRIVER_VERSION.run; fi

# ******************************************************************************
# REMOVED FABRIC MANAGER RHEL WORK FOR NOW - HAVEN'T ATTEMPTED INCLUSION
# ******************************************************************************
# Install fabric-manager packages
# RUN if [ "$DRIVER_TYPE" != "vgpu" ] && [ "$TARGETARCH" != "arm64" ]; then \
#     versionArray=(${DRIVER_VERSION//./ }); \
#     DRIVER_BRANCH=${versionArray[0]}; \
#     if [ ${versionArray[0]} -ge 470 ] || ([ ${versionArray[0]} == 460 ] && [ ${versionArray[1]} -ge 91 ]); then \
#       fmPackage=nvidia-fabric-manager-${DRIVER_VERSION}-1; \
#     else \
#       fmPackage=nvidia-fabricmanager-${DRIVER_BRANCH}-${DRIVER_VERSION}-1; \
#     fi; \
#     nscqPackage=libnvidia-nscq-${DRIVER_BRANCH}-${DRIVER_VERSION}-1; \
#     dnf module enable -y nvidia-driver:${DRIVER_BRANCH} && \
#     dnf install -y ${fmPackage} ${nscqPackage}; fi

COPY nvidia-driver /usr/local/bin

WORKDIR /usr/src/nvidia-$DRIVER_VERSION

COPY ocp_dtk_entrypoint /usr/local/bin
COPY common.sh /usr/local/bin

COPY --from=build /work/vgpu-util /usr/local/bin

WORKDIR /drivers

ARG PUBLIC_KEY=empty
COPY ${PUBLIC_KEY} kernel/pubkey.x509

ARG PRIVATE_KEY
ARG KERNEL_VERSION=latest

LABEL io.k8s.display-name="NVIDIA Driver Container"
LABEL name="NVIDIA Driver Container"
LABEL vendor="NVIDIA"
LABEL version="${DRIVER_VERSION}"
LABEL release="N/A"
LABEL summary="Provision the NVIDIA driver through containers"
LABEL description="See summary"

# Add NGC DL license from the CUDA image
COPY --from=build /NGC-DL-CONTAINER-LICENSE /licenses/NGC-DL-CONTAINER-LICENSE

# Install / upgrade packages here that are required to resolve CVEs
ARG CVE_UPDATES
RUN if [ -n "${CVE_UPDATES}" ]; then \
        yum update -y ${CVE_UPDATES} && \
        rm -rf /var/cache/yum/*; \
    fi

# Remove cuda repository to avoid GPG errors
RUN rm -f /etc/yum.repos.d/cuda.repo

ENTRYPOINT ["nvidia-driver", "init"]
