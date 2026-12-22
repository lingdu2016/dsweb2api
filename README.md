# deepseek-web2api Docker 镜像

自动把上游 [snake-aabb-wtf/deepseek-web2api-free](https://github.com/snake-aabb-wtf/deepseek-web2api-free) 构建成 Docker 镜像并推送到 GHCR。本仓库不保存上游源码，也不修改上游业务代码。

> 上游是把 DeepSeek 网页端转换为 API 的非官方项目，使用它可能违反 DeepSeek 服务条款，账号有被限制或封禁的风险。请自行评估。

本仓库镜像地址：`ghcr.io/lingdu2016/dsweb2api:latest`。

## 1. 仓库结构

```text
.
├── .github/workflows/build-image.yml
├── .dockerignore
├── Dockerfile
└── README.md
```

## 2. 手动触发构建

仓库页面 → **Actions** → **Build image** → **Run workflow**。手动触发总是会构建。

其他触发方式：

- 推送 `Dockerfile`、`.dockerignore` 或工作流文件到 `main`。
- **每月 25 日北京时间 11:00（UTC 03:00）自动检查上游更新。** 如果上游提交和版本 Tag 都已经构建过，则跳过；发现新版本则自动构建并推送镜像。

GitHub Actions 定时任务可能出现延迟。公开仓库 60 天没有活动时，定时任务可能被自动停用，需要到 Actions 页面重新启用。

## 3. 指定上游分支或 Tag

在 Run workflow 的 `ref` 中填写 `main`、`v4.3.1` 等；留空表示上游默认分支。

| 镜像标签 | 含义 |
|---|---|
| `latest` | 仅当构建的提交等于上游默认分支最新提交时更新 |
| `sha-<前 12 位>` | 对应上游提交 |
| `v4.3.1` 等 | 指定了该 Tag，或该提交上带有此 Tag |

构建旧版本不会覆盖 `latest`。定时任务只跟踪默认分支，没有被它赶上的 Tag 可手动构建。过旧的版本若结构不同，会在结构检查处报错。

## 4. 查看日志和 Commit SHA

Actions → 点开某次运行：**Summary** 页面显示 Commit SHA、分支或 Tag、推送的镜像标签；**Clone upstream** 步骤的日志里也有同样信息。

已拉取的镜像可这样查：

```bash
docker image inspect ghcr.io/lingdu2016/dsweb2api:latest \
  --format '{{ index .Config.Labels "org.opencontainers.image.revision" }}'
```

## 5. 镜像地址与拉取

镜像地址：

```text
ghcr.io/lingdu2016/dsweb2api:latest
```

拉取镜像：

```bash
docker pull ghcr.io/lingdu2016/dsweb2api:latest
```

新建的 GHCR 包默认是私有的，二选一：

- 包页面 → Package settings → Change visibility → Public（公开后任何人都能拉取）。
- 保持私有：创建只含 `read:packages` 权限的 Personal access token (classic)，然后执行：

```bash
docker login ghcr.io -u lingdu2016
```

密码填该 token。第三方平台则填到它的“镜像仓库凭证”中。

镜像目前只构建 `linux/amd64`。

## 6. 第三方平台部署

| 配置项 | 值 |
|---|---|
| 镜像 | `ghcr.io/lingdu2016/dsweb2api:latest` |
| 容器端口 | `8080` |
| 持久化目录 | `/app/data` |
| 必填环境变量 | `DEEPSEEK_ADMIN_PASSWORD` |
| 实例数 | **1**（不要多副本） |

启动命令保持默认。用命令行部署的等价写法：

```bash
mkdir -p /opt/web2api/data
sudo chown -R 10001:10001 /opt/web2api/data

docker run -d --name web2api --restart unless-stopped \
  -p 8080:8080 \
  -v /opt/web2api/data:/app/data \
  -e DEEPSEEK_ADMIN_PASSWORD='换成你的强密码' \
  -e DEEPSEEK_ENCRYPTION_KEY='换成你的密钥' \
  ghcr.io/lingdu2016/dsweb2api:latest
```

### Docker Compose（YAML）部署

新建 `docker-compose.yml`：

```yaml
services:
  web2api:
    image: ghcr.io/lingdu2016/dsweb2api:latest
    container_name: web2api
    restart: unless-stopped
    ports:
      - "${HOST_PORT:-8080}:8080"   # 只有左边的宿主机端口可改
    volumes:
      - ./data:/app/data
    environment:
      DEEPSEEK_ADMIN_PASSWORD: "${DEEPSEEK_ADMIN_PASSWORD:?请设置强管理密码}"
      DEEPSEEK_ENCRYPTION_KEY: "${DEEPSEEK_ENCRYPTION_KEY:-}"
```

在同目录新建 `.env`（不要提交到 GitHub）：

```dotenv
HOST_PORT=9000
DEEPSEEK_ADMIN_PASSWORD=换成你的强密码
DEEPSEEK_ENCRYPTION_KEY=
```

密码或密钥含 `$` 时，请用单引号包住整个值。第 9 节的其他变量需要写进 `environment` 才会传入容器。

启动：

```bash
mkdir -p data && sudo chown -R 10001:10001 data
docker compose up -d
```

## 7. 端口映射

容器监听 `0.0.0.0:8080`。`-p 宿主机端口:8080`，例如 `-p 9000:8080` 后访问 `http://服务器IP:9000/webui`。

8080 被占用时换一个空闲的宿主机端口即可（Compose 改 `.env` 中的 `HOST_PORT`），无需重新构建。若使用 `network_mode: host`，端口映射不生效，需用环境变量 `PORT` 修改监听端口。

公网访问请使用平台提供的 HTTPS 域名，否则管理密码和 API Key 会明文传输。

## 8. 挂载 /app/data

容器以 UID/GID `10001` 运行，宿主机目录必须对它可写：

```bash
sudo chown -R 10001:10001 <目录>
```

如果平台不允许改目录属主，请改用平台的“数据卷 / Volume”功能。Docker 命名卷首次挂载时会继承镜像内的属主：

```bash
-v web2api-data:/app/data
```

目录内包含账号凭证和 API Key 数据库，请备份并限制访问。

## 9. 环境变量

| 变量 | 默认 | 说明 |
|---|---|---|
| `DEEPSEEK_ADMIN_PASSWORD` | `admin` | **必须设置**。为默认值或弱密码时容器拒绝启动 |
| `DEEPSEEK_ENCRYPTION_KEY` | 空 | 建议设置，加密 `accounts.json`。丢失后无法解密，请妥善保存 |
| `DEEPSEEK_MAX_CONCURRENCY` | `2` | 上游最大并发 |
| `THINKING` / `SEARCH` | `auto` | `auto` / `enabled` / `disabled` |
| `MODEL_NAME` | `deepseek-chat` | 对外模型名 |
| `CLIENT_RPM_PER_KEY` / `CLIENT_RPM_PER_IP` | `60` / `120` | 限流，0 为不限 |
| `ALLOWED_ORIGINS` | 空 | 浏览器跨域白名单，逗号分隔 |
| `TRUSTED_PROXIES` | 空 | 可信反向代理 IP/CIDR |
| `LOG_LEVEL` / `LOG_FORMAT` | `INFO` / `json` | 日志 |

生成加密密钥：

```bash
docker run --rm ghcr.io/lingdu2016/dsweb2api:latest \
  python -c "from cryptography.fernet import Fernet; print(Fernet.generate_key().decode())"
```

完整列表见上游 [`.env.example`](https://github.com/snake-aabb-wtf/deepseek-web2api-free/blob/main/.env.example)。敏感值只填在部署平台，不要提交到仓库。不要开启 `ALLOW_UNAUTHENTICATED_API`。

## 10. 添加 DeepSeek 账号

1. 浏览器登录 https://chat.deepseek.com，按 F12 打开 **Network**，发一条消息。
2. 点开一个请求（如 `chat/completion`），从请求头复制 `Authorization` 中 `Bearer` 后面的值（Token）和完整的 `Cookie`。
3. 打开 `http://你的地址:8080/webui`，用管理密码登录。
4. 进入账号池页面 → **添加账号**，粘贴 Token 和 Cookies。

## 11. 客户端 API Key

WebUI → 设置页 → 生成 API Key。没有任何 Key 时 `/v1/*` 返回 503。

客户端 Base URL 填 `http://你的地址:8080/v1`，模型 `deepseek-chat`：

```bash
curl http://你的地址:8080/v1/chat/completions \
  -H "Authorization: Bearer 你的APIKey" \
  -H "Content-Type: application/json" \
  -d '{"model":"deepseek-chat","messages":[{"role":"user","content":"你好"}]}'
```

## 12. 更新镜像

**自动更新检查时间：每月 25 日北京时间 11:00（UTC 03:00）。**

GitHub Actions 自动检查上游是否有新提交或版本 Tag：

- 有新版本：自动构建并推送 GHCR。
- 没有新版本：跳过构建。
- 也可以进入 Actions 页面手动运行工作流。

更新完成后，在平台上点击“重新拉取并部署”。

命令行更新：

```bash
docker pull ghcr.io/lingdu2016/dsweb2api:latest
docker rm -f web2api
```

然后重新执行第 6 节的 `docker run` 命令。

使用 Compose 部署时执行：

```bash
docker compose pull && docker compose up -d
```

数据保留在挂载目录中。回滚时把镜像标签换成旧的版本号或 `sha-...`。更新后管理后台需要重新登录。

## 13. 排查

| 现象 | 处理 |
|---|---|
| 启动即退出，`Refusing to start with default admin password`（退出码 2） | 设置强密码 `DEEPSEEK_ADMIN_PASSWORD` |
| `FATAL: /app/data 不可写` | 按第 8 节修改属主或改用数据卷 |
| 结构检查报错 | 上游结构变了，按错误信息修改 `Dockerfile` 对应位置和工作流检查项 |
| `npm ci` 失败 | 通常是上游 lock 文件与 `package.json` 不一致，或要求更高的 Node 版本 |
| `pip install` 失败 | 检查新依赖是否支持 Python 3.12，必要时修改两处 `FROM python:` |
| Smoke test 失败 | 查看该步骤打印的容器日志 |
| 推送时 `denied` | 确认工作流含 `packages: write`；若同名包早已存在，在 Package settings → Manage Actions access 中给本仓库 Write 权限 |
| 拉取时 `unauthorized` | 见第 5 节 |
| 页面打不开 | 确认映射到容器 8080；若平台自动注入 `PORT`，服务会监听该端口，请保持一致 |
| `/v1` 返回 503 | 检查是否已生成 API Key、账号是否可用 |
| 账号认证失败 | Token/Cookie 过期，在账号池中更新 |
