# Nim toolchain for nim-to-autolisp.
#
# Run it through ./dev, which bind-mounts the repo at /work and maps the host
# user in with --userns=keep-id so everything the container writes stays owned
# by you.
FROM docker.io/nimlang/nim:2.4.0

# Every writable path the toolchain uses is either inside the bind mount
# (gitignored) or /tmp, so the image needs no user account of its own and
# nothing lands in a root-owned $HOME.
ENV HOME=/tmp \
    NIMBLE_DIR=/work/.nimbledeps \
    XDG_CACHE_HOME=/work/.cache \
    NIMBLE_NO_COLOR=0

WORKDIR /work
CMD ["bash"]
