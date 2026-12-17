FROM registry.fedoraproject.org/fedora:40
RUN dnf -y --setopt=install_weak_deps=False install clang lld llvm rpm-build python3-pillow make && dnf clean all
