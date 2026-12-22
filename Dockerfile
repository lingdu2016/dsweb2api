# syntax=docker/dockerfile:1
# 构建上下文是【上游源码根目录】，不是本仓库根目录（见 build-image.yml）。

# ---------- 阶段 1：构建 WebUI ----------
FROM node:22-bookworm-slim AS webui
# 【上游 WebUI 目录改名时，修改本阶段的 webui-new/】
WORKDIR /build/webui-new
COPY webui-new/package.json webui-new/package-lock.json webui-new/.npmrc ./
RUN npm ci --no-audit --no-fund
COPY webui-new/ ./
# 【上游构建命令或输出目录 (dist) 变化时，修改这里和阶段 3 的 COPY --from=webui】
RUN npm run build && test -f dist/index.html && test -d dist/assets

# ---------- 阶段 2：安装 Python 依赖 ----------
FROM python:3.12-slim-bookworm AS deps
ENV PIP_DISABLE_PIP_VERSION_CHECK=1
RUN python -m venv /opt/venv
COPY requirements.txt /tmp/requirements.txt
RUN /opt/venv/bin/pip install --no-cache-dir -r /tmp/requirements.txt

# ---------- 阶段 3：运行镜像 ----------
FROM python:3.12-slim-bookworm
ENV PATH=/opt/venv/bin:$PATH \
    PYTHONUNBUFFERED=1 \
    PYTHONDONTWRITEBYTECODE=1 \
    TIKTOKEN_CACHE_DIR=/opt/tiktoken \
    HOST=0.0.0.0 \
    PORT=8080

COPY --from=deps /opt/venv /opt/venv
# 预下载 tiktoken 编码表，运行时无需联网下载
RUN python -c "import tiktoken; tiktoken.get_encoding('cl100k_base')" \
    && chmod -R a+rX /opt/tiktoken

WORKDIR /app
# 完整复制上游源码（含 sha3_wasm_bg.wasm），上游新增模块目录时不会遗漏
COPY . /app/
# 运行时只需要前端构建产物
RUN rm -rf /app/webui-new /app/data
COPY --from=webui /build/webui-new/dist /app/webui-new/dist

RUN groupadd --gid 10001 app \
    && useradd --uid 10001 --gid 10001 --no-create-home --shell /usr/sbin/nologin app \
    && mkdir -p /app/data \
    && chown 10001:10001 /app/data \
    && chmod 700 /app/data \
    && test -f /app/server.py \
    && test -f /app/sha3_wasm_bg.wasm

USER 10001:10001
EXPOSE 8080

HEALTHCHECK --interval=30s --timeout=8s --start-period=20s --retries=3 \
    CMD python -c "import os,urllib.request; urllib.request.urlopen('http://127.0.0.1:%s/health' % os.environ.get('PORT','8080'), timeout=5)"

# 单进程启动。取消 WEB_CONCURRENCY，避免部署平台注入后变成多 Worker。
# 【上游启动入口变化时，修改下面的 "python server.py"】
CMD ["sh", "-c", "if [ ! -w /app/data ]; then echo \"FATAL: /app/data 不可写，当前 UID=$(id -u)。请在宿主机执行: chown -R 10001:10001 <挂载目录>\" >&2; exit 1; fi; unset WEB_CONCURRENCY; exec python server.py"]
