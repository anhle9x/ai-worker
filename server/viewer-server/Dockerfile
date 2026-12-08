# The image of AI Worker Viewer's ID server (aiwv-id) and relay (aiwv-relay), built on the board's server by viewer-server.sh.
# The two programs are the unchanged static builds from the open-source server image below (AGPL-3.0, see THIRD-PARTY.md),
# pinned by the digest of its multi-architecture index (version 1.1.16: linux/amd64, linux/arm64, linux/arm/v7), and only renamed.
# The renaming happens in a busybox stage (also pinned), so the finished image holds only the two renamed files.
# Ảnh của máy chủ ID (aiwv-id) và máy chủ chuyển tiếp (aiwv-relay) của AI Worker Viewer, viewer-server.sh dựng trên máy chủ bảng nhóm.
# Hai chương trình là bản dựng tĩnh, giữ nguyên, lấy từ ảnh máy chủ mã nguồn mở dưới đây (AGPL-3.0, xem THIRD-PARTY.md),
# ghim bằng mã băm của chỉ mục đa kiến trúc (bản 1.1.16: linux/amd64, linux/arm64, linux/arm/v7), chỉ đổi tên.
# Việc đổi tên làm ở một bước busybox (cũng ghim), nên ảnh dựng xong chỉ chứa hai file đã đổi tên.
FROM rustdesk/rustdesk-server@sha256:8ecdab65deb7c84652a626380e31d11a8f1fbafd97916d57f95c20628f943c00 AS upstream

# busybox 1.37.0, pinned the same way
# busybox 1.37.0, ghim cùng cách
FROM busybox@sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec AS rename
# marks the leftovers of this stage, so viewer-server.sh can take them away after the build
# đánh dấu phần thừa của bước này, để viewer-server.sh gỡ chúng đi sau khi dựng
LABEL ai-worker-viewer.stage=rename
COPY --from=upstream /usr/bin/ /in/
RUN mkdir /out && mv /in/hbbs /out/aiwv-id && mv /in/hbbr /out/aiwv-relay

FROM scratch
COPY --from=rename /out/ /usr/bin/
ENV HOME=/root
WORKDIR /root
LABEL org.opencontainers.image.title="ai-worker-viewer-server" \
      org.opencontainers.image.description="AI Worker Viewer's ID server (aiwv-id) and relay (aiwv-relay)" \
      org.opencontainers.image.version="1.1.16" \
      org.opencontainers.image.licenses="AGPL-3.0"
