# 归位 · 智能收纳管理系统

一个「房间 → 多级容器 → 物品」的家庭收纳管理系统。后端提供完整 REST API，并把所有数据操作注册为 LangChain 工具交给 DeepSeek 调用；桌面管理后台使用 Vue 3 和 Element Plus，iOS 客户端使用 SwiftUI。两个客户端直接使用同一套 API 和服务器数据。

## 功能

- **房间与容器图标**：按名称自动选图标，也可在编辑页手动选择。iOS 使用系统图标，网页使用对应图案；旧数据无需逐项设置。
- **房间 / 容器 / 物品三级收纳**：容器支持无限层级嵌套，物品可移动、搜索，支持在库、借出、在公司、用完、已丢弃。将物品标为「在公司」时，当前位置显示为操作账号的昵称（未设则用用户名）对应的公司，同时保留原收纳位置。普通编辑不会转移公司；可显式「改标到我的公司」，或移动回具体房间/容器时自动恢复「在库」。
- **分类与标签**：每件物品有且只有一个大类，可拥有多个标签。
- **色系（可选）**：物品可标记黑色、白色、蓝色等色系，支持按色系筛选，也可在后台或 AI 对话中自定义取值；拍照识图会识别主体颜色并自动填入色系。
- **日期与保质期（可选）**：物品可记录购买日期、生产日期、有效期与过期时间；日期统一为 `YYYY-MM-DD`，物品列表会对已过期物品做醒目标记。
- **AI 收纳助手**：自然语言查询与操作，例如「把电视遥控器放到客厅/电视柜/上层抽屉」「盘点一下书房」。AI 只能通过 29 个工具读写数据，所有改动真实落库并记录操作日志。回复支持 Markdown；涉及具体物品时以卡片展示图片、位置、分类、标签、数量与状态。
- **天气感知**：系统每小时通过 Open-Meteo 免费接口刷新天津天气并缓存到数据库，AI 对话会注入 `{weather}` 占位符，也可通过 `get_weather` 工具查询温度、体感、湿度与降水概率。
- **可编辑提示词**：对话系统提示词与拍照识图提示词都可以在后台「AI 提示词」页编辑、保存、恢复默认，保存后立即生效，无需重启或改 `.env`。
- **Token 统计**：每次模型调用都会记录输入/输出 token；工具调用展示所属轮次的 token 消耗，每条回复显示本轮合计，页面顶部显示当前会话累计，会话列表显示每个会话的总量。
- **会话管理**：会话列表可查看、切换、删除；「新建会话」立即开启独立上下文，历史会话仍保留在服务端。
- **拍照识物**：上传照片，经 DeepSeek 视觉模型（`deepseek-flash`）识别名称、描述、分类、标签、数量、色系与建议位置，确认后一键入库。
- **以图找相似**：识图结果会立即与已有物品做本地描述匹配，按相似度展示「名称 / 分类 / 标签 / 描述」相近的物品，并在卡片上给出匹配原因，避免重复入库。
- **多物品识别（可选）**：接入 YOLOE 开放词汇 + 实例分割模型，自动检测并精确抠出照片中的多件物品，逐件识别后一次性批量入库。
- **图片管理**：独立的文件管理页，可按文件名、关联状态筛选，查看占用空间、预览大图、下载、单张或批量删除已上传的图片。
- **桌面管理后台**使用固定分组侧栏、桌面筛选器和数据表格管理库存、图片、AI 提示词与操作日志。图片识物支持选择文件和拖拽上传。
- **iOS 客户端**使用 SwiftUI 操作服务器中的库存和 AI 会话，从相机或相册添加物品照片。
- **家庭双角色 + JWT**：支持一个管理员和独立成员账号，密码使用 werkzeug 加盐哈希存入数据库；登录后签发 Token，支持 `Authorization: Bearer`、`X-Auth-Token` 以及图片 URL 的 `?token=`。
- **文件存储**：图片按 `YYYY/MM` 分目录保存，UUID 文件名，数据库只存相对路径；访问图片需要 Token。

## 技术栈

| 层 | 技术 |
| --- | --- |
| 后端 | Python 3.11+、Flask 3、Flask-SQLAlchemy、SQLite、PyJWT、Pydantic 2、Pillow |
| AI | LangChain Core、langchain-deepseek（ChatDeepSeek）、手写 tool-calling 循环 |
| 视觉 | DeepSeek 多模态 `deepseek-flash`（OpenAI 兼容 `/chat/completions`） |
| 桌面管理后台 | Vue 3、Vite 6、Element Plus、Pinia、Vue Router、Axios、dayjs |
| iOS | iOS 26+、SwiftUI、Foundation URLSession |

## 目录结构

```text
guiwei-server/
├── backend/
│   ├── app/
│   │   ├── api/            # REST 接口（auth/rooms/containers/items/...）
│   │   ├── models/         # SQLAlchemy 模型
│   │   ├── services/       # 业务层，API 与 AI 工具共用
│   │   ├── tools/          # 28 个 LangChain @tool
│   │   ├── schemas/        # Pydantic 请求模型
│   │   ├── utils/          # 响应、认证、序列化、错误
│   │   ├── seed.py         # 演示数据
│   │   └── __init__.py     # 应用工厂、认证守卫、CLI
│   ├── tests/              # pytest（43 项）
│   ├── instance/           # SQLite 数据库（自动生成）
│   ├── uploads/            # 图片文件（自动生成）
│   ├── .env.example
│   ├── requirements.txt
│   └── run.py
├── frontend/
│   ├── src/
│   │   ├── api/            # Axios 接口封装
│   │   ├── components/     # 物品表单等
│   │   ├── layouts/        # 桌面后台框架
│   │   ├── stores/         # Pinia（登录态）
│   │   ├── views/          # 概览、房间、物品、AI、识图、日志
│   │   └── utils/          # 日期、状态、图片处理
│   ├── vite.config.js      # 开发代理 /api → 127.0.0.1:5556
│   └── package.json
└── guiwei-ios/
    ├── GuiWei.xcodeproj
    └── GuiWei/
        ├── App/            # SwiftUI 应用入口和导航
        ├── Core/           # 网络、认证和数据格式化
        ├── Features/       # 按功能组织的页面、模型和工作流
        └── Shared/         # 共用视图组件和样式
```

## 快速开始

### 0. 一键启动脚本

根目录提供 Windows 与 Shell 两套脚本，会自动创建虚拟环境、安装依赖、生成 `.env`（若不存在）：

| 平台 | 后端 | 前端 |
| --- | --- | --- |
| Windows | 双击 `start-backend.bat` | 双击 `start-frontend.bat` |
| macOS / Linux / Git Bash | `./start-backend.sh` | `./start-frontend.sh` |

两个终端分别运行后端与前端，然后在服务器本机打开 `http://127.0.0.1:5173`。首次使用 Shell 脚本前可执行 `chmod +x start-*.sh`。iPhone 的配置见下文「iOS 客户端」。

### 家庭成员账号

管理员仍然使用原账号。升级前备份 SQLite 和图片目录；原库存和照片不分家，原 AI 对话归原管理员。可在网页右上角账号菜单选择「添加家庭成员」。也可进入 `backend` 并激活虚拟环境后执行：

```bash
python -m flask --app run.py create-member --username <成员账号>
```

在终端按提示设置密码，成员在 iPhone 或网页用自己的账号登录，可查找、拍照入库、编辑和移动物品。分类和标签的独立管理、房间和容器配置、删除物品、图片管理、操作日志、AI 提示词和余额由管理员管理。录入物品时可沿用现有流程自动添加新分类或标签。两人的 AI 历史互不开放，管理员也不能透过操作日志读取成员的聊天记录；AI 的库存写操作会记录操作者。成员端服务失败会显示问题编号，可在网页后台「操作日志 → 使用故障」查找；离线或请求尚未到达服务器时不产生后台记录。旧客户端仍可登录，但要更新后才会隐藏不可用入口。

### 容器二维码 / NFC 标签

1. 给后端安装更新后的依赖，并在 `backend/.env` 设置 `CONTAINER_LABEL_ORIGIN`。填写 iPhone 能访问的固定地址（协议、主机名和可选端口，不带路径）。建议使用可信 HTTPS；如果只在可信家庭 Wi-Fi 试用，可以填 `http://你的Mac名称.local:5555` 对应的实际 ASCII 主机名。不要用 localhost 或会变动的 IP，也不用为了标签把管理后台放到公网。
2. 重启后端并更新管理网页。管理员进入「房间与容器 → 容器右侧 … → 二维码 / NFC」，生成后下载二维码，或复制同一条链接，用 iPhone 上的 NFC Tools 写入空白的 NTAG213（选择 URL 记录，不要设为只读）。
3. 用 iPhone 相机扫码，或亮屏靠近 NFC 标签后点通知。第一版在浏览器打开手机清单页，按需用归位账号登录，不需要更新 iOS App。清单包含子容器里的物品。
4. 改名、移动容器、增减物品，不需要改写贴纸。标签丢失可以在原菜单停用，重新生成后旧链接失效。改入口域名或端口会影响已写的标签，批量制作前先用两台手机测试一张。

链接不包含账号凭据；登录后才能取清单。移动清单入口和仅在 Mac 本机使用的管理后台是分开的。若已有公网代理，不要把标签的内网入口新加到公网代理。HTTP 试用不加密登录流量，勿在公共 Wi-Fi 使用。

### 1. 后端（手动）

```bash
cd backend
python -m venv .venv

# Windows PowerShell
.venv\Scripts\Activate.ps1
# macOS / Linux
# source .venv/bin/activate

pip install -r requirements.txt

# 首次运行：复制配置模板并修改密钥
# Windows: copy .env.example .env
# macOS/Linux: cp .env.example .env

python run.py
```

使用 `.env.example` 启动时，服务监听 `0.0.0.0:5555`，本机可访问 `http://127.0.0.1:5555`。首次启动会自动建表，并按 `ADMIN_USERNAME` / `ADMIN_PASSWORD` 创建管理员。模板仅提供默认账号 `admin`，不提供默认密码。已有数据库使用其中保存的管理员密码。

可选：写入演示数据（仅空库可用）。

```bash
python -m flask --app run.py seed-demo
```

#### 登录保护（家庭内网）

- 新建管理员/成员、修改和重置密码统一要求 15–128 个字符，拒绝少量内置的常见弱密码、重复密码和显而易见的账号衍生密码。不强制符号组合，可用密码管理器生成；已有账号密码不被强制失效，建议主动修改。
- 默认限速窗口为 15 分钟：同一来源最多 30 次登录请求、同一账号最多 12 次登录尝试、同一来源和账号组合最多 5 次。成功登录也计入窗口；拒绝的请求不会延长已触发的桶窗口。达到上限会返回 429 和等待时间。已有会话不受限速影响。
- IPv6 按 /64、IPv4 按 IP 计数。限制状态保存在共用数据库中；默认 SQLite 需要 3.35+。不直接信任客户端的转发头；如使用反向代理，默认按代理连接来源计数，生产部署需单独配置受信任的客户端 IP 传递。
- 未配置或仍使用示例 JWT 密钥时，会写入持久随机密钥 `backend/instance/.jwt-secret`。首次更换示例密钥后旧会话需要重新登录；明确配置的自定义密钥不变。
- 网页管理后台监听本机回环地址。iPhone 从公网访问时，通过 HTTPS 转发服务连接 API。关闭 Flask 调试，部署前备份现有数据库。

### 2. 前端（手动）

```bash
cd frontend
npm install
npm run dev
```

在服务器本机打开 `http://127.0.0.1:5173`，使用管理员账号登录。Vite 会把 `/api` 代理到本机管理端口 `127.0.0.1:5556`。在 `backend/.env` 中填入 `TUNNEL_PUBLIC_URL` 后，可在「系统管理 → 内网穿透」查看公网 HTTPS 地址和健康检测结果。

在「系统管理 → 用户管理」可添加家庭成员、编辑用户名、昵称和家庭身份，或把成员停用到指定时间。停用时已有会话失效。到期或手动恢复后，成员可以重新登录。「操作日志」可按操作者筛选接口结果和数据变更。每位用户都能在网页的「个人资料」或 iOS 的「我的」查看自己的用户名和昵称，并修改昵称。AI 文字和语音对话会使用当前用户的资料。文字、语音和拍照识图提示词均支持 `{user_profile}`，识图只在模板使用该占位符时传入用户资料。

### 3. iOS 客户端

1. 启动 Flask 后端，然后在 Xcode 打开 `guiwei-ios/GuiWei.xcodeproj`，选择 `GuiWei` scheme 运行。归位 App 支持 iOS 18 及以上版本。
2. 在登录页输入归位账号。App 优先连接局域网 Mac mini，无法连接时自动使用公网 HTTPS。两条连接共用账号、会话和 AI 历史，首页顶栏显示当前连接。真机的局域网地址是 `http://WttchsdeMac-mini.local:5555`，模拟器使用 `http://127.0.0.1:5555`。
3. 登录后可以说「嘿 Siri，用归位查找物品」。Siri 会询问物品名称，并读出登记的位置。如果归位已启用面容 ID 且会话已锁定，完成验证后会继续本次查询。「我的 → Siri」可以打开归位在系统「快捷指令」里的「查找物品」。
4. 登录后使用底部的「首页」「收纳」「助手」「拍照」和「我的」。在「收纳」可浏览房间和容器，点击顶部放大镜可全局搜索。在「拍照」可选识别模式、拍照或从相册导入。

在「我的 → 外观」可选择青玉、雾蓝、暖杏、藤紫和石墨配色，明暗模式可跟随系统或固定为浅色、深色。设置保存在当前设备。

支持面容 ID 的 iPhone 可在首次密码登录后，从「我的」选择「启用面容 ID」。App 退到后台或选择「锁定归位」后，可在登录页点「面容 ID 登录」。会话过期时需重新输入账号密码，主动退出登录会清除这台设备上的面容 ID 登录会话。

AltStore Classic 可从公网 HTTPS 地址的 `/altstore` 页面添加归位源。发布新版 IPA 时递增 Xcode Build 号，构建并打包后运行 `python3 guiwei-ios/publish.py 路径.ipa HTTPS根地址 --notes "更新说明"`。脚本从 IPA 读取版本、最低系统版本和权限，并更新发布源。

从 macOS 拷贝 `GuiWei.app` 到 `Payload` 时使用 `ditto --norsrc --noextattr`，再用 `zip -X -qr GuiWei.ipa Payload` 打包。发布脚本会拒绝 `._` 和 `__MACOSX` 元数据文件。

### 4. 验证

```bash
curl http://127.0.0.1:5555/api/health
# {"code":0,"message":"ok","data":{"status":"ok","database":"ok",...}}
```

## 配置说明

所有配置通过 `backend/.env` 或环境变量提供，完整模板见 `.env.example`。

| 变量 | 说明 |
| --- | --- |
| `SECRET_KEY` / `JWT_SECRET` | Flask 与 JWT 密钥，生产环境必须修改 |
| `JWT_EXPIRES_HOURS` | Token 有效期，默认 168 小时 |
| `DATABASE_URL` | SQLAlchemy 连接串，留空时使用 `backend/instance/guiwei.db` |
| `UPLOAD_FOLDER` | 图片目录，默认 `backend/uploads` |
| `MAX_UPLOAD_MB` | 单张图片大小上限，默认 20 |
| `CORS_ORIGINS` | 允许的前端来源，逗号分隔 |
| `ADMIN_USERNAME` / `ADMIN_PASSWORD` | 首次启动创建的管理员账号 |
| `DEEPSEEK_API_KEY` | DeepSeek 对话模型密钥；留空时 AI 对话返回 503 |
| `DEEPSEEK_API_BASE` / `DEEPSEEK_MODEL` | 默认 `https://api.deepseek.com` / `deepseek-flash` |
| `AI_MAX_ITERATIONS` | 单轮对话最多工具调用轮数，默认 8 |
| `VISION_API_BASE` / `VISION_API_KEY` / `VISION_MODEL` | 视觉识图覆盖项；默认复用 DeepSeek 的 Base/Key，模型为 `deepseek-flash` |
| `YOLO_MODEL` / `YOLO_CLASSES` / `YOLO_CONFIDENCE` | 多物品检测模型（默认 `yoloe-11l-seg.pt`）、开放词汇类别与置信度（需安装 `requirements-yolo.txt`） |
| `YOLO_IMAGE_SIZE` / `YOLO_IOU` / `YOLO_CROP_PADDING` | 推理分辨率（默认 1280）、NMS IoU、裁切外扩比例 |
| `YOLO_MAX_OBJECTS` / `YOLO_MIN_CROP_SIDE` | 单张照片最多入库数量、切割后最小短边像素（低于该值忽略） |
| `YOLO_USE_MASK` / `YOLO_MASK_CUTOUT` / `YOLO_DEVICE` | mask 识别图开关、白底抠图开关、推理设备（留空自动选 mps/cpu） |
| `YOLO_TEMP_TTL_MINUTES` | 未入库裁切图的保留时间，过期自动删除 |
| `YOLO_WEIGHTS_DIR` / `YOLO_DEVICE` | 模型与 CLIP 权重缓存目录（默认 `backend/weights`）、推理设备（如 `mps`） |
| `WEATHER_ENABLED` / `WEATHER_CITY` | 天气缓存开关与城市，默认开启、天津 |
| `WEATHER_LATITUDE` / `WEATHER_LONGITUDE` | 城市坐标，默认天津（39.0842, 117.2009） |
| `WEATHER_REFRESH_MINUTES` | 自动刷新间隔（分钟），默认 60，最小 5 |
| `WEATHER_TIMEOUT` / `WEATHER_API_BASE` | 请求超时（秒）与 Open-Meteo 接口地址 |
| `AUTO_CREATE_DB` / `AUTO_BOOTSTRAP_ADMIN` | 启动时自动建表 / 建管理员 |
| `FLASK_DEBUG` / `HOST` / `PORT` | 开发调试开关、监听地址与端口（`.env.example` 默认 `0.0.0.0:5555`，手机可经局域网访问；只想本机访问时改为 `127.0.0.1`） |
| `SERVE_FRONTEND` | 可选，由 Flask 在本机回环地址托管 `frontend/dist` |
| `TUNNEL_PUBLIC_URL` | 穿透服务分配的 HTTPS 根地址，供管理后台检测公网访问状态 |

### AI 对话

在 `.env` 填入：

```dotenv
DEEPSEEK_API_KEY=sk-...
DEEPSEEK_MODEL=deepseek-flash
```

重启后端后，后台「AI 收纳助手」即可使用。默认系统提示词要求模型：只通过工具操作、名称不唯一时先询问、删除操作必须显式 `confirm=true`、优先用 `move_item` 处理「把某物放到某处」、创建物品时只补全有依据的分类/标签/色系。提示词可在后台「AI 提示词」页直接编辑，见下文。

### AI 语音输入（可选）

桌面后台和 iOS 的「助手」都支持流式对话。iOS 按住说话，松开发送，向上拖动后松开可取消。桌面后台点麦克风开始录音，再点「结束并发送」。每段最多 60 秒。聊天立即显示语音消息并更新发送、解析和回复状态。解析成功后显示转写文字，再逐段显示助手回复。归位服务器用 faster-whisper 本地转写，中文字幕统一转成简体。DeepSeek 接收转写文字，录音不会进入会话或图片库。

在运行归位后端的 Mac mini 上进入项目目录，使用后端已有的 Python 环境安装语音依赖，然后重启服务：

```bash
backend/.venv/bin/python -m pip install -r backend/requirements-voice.txt
```

默认使用 `small` 多语种模型并优先识别普通话。可在 `backend/.env` 设置 `WHISPER_LANGUAGE=auto` 自动检测语言，或设置 `WHISPER_MODEL=base` 降低机器负载。首次识别会下载模型，默认存储在 `backend/weights/whisper`，也可用 `WHISPER_CACHE_DIR` 指定位置。若服务器无法访问模型仓库，可以把已有的 CTranslate2 Whisper 模型目录填写到 `WHISPER_MODEL`。

Mac mini 上可通过 `localhost` 打开管理后台并允许浏览器访问麦克风。

### 拍照识图

DeepSeek 的 `deepseek-flash` 已支持图片输入，默认复用对话配置，无需额外设置：

```dotenv
DEEPSEEK_API_KEY=sk-...
DEEPSEEK_MODEL=deepseek-flash
```

识图请求使用 OpenAI 兼容的 `POST https://api.deepseek.com/chat/completions`，图片以 base64 data URL 放在 `messages[].content` 的 `image_url` 块中，支持 JPEG / PNG / GIF / WebP（单图 ≤ 32 MiB）。

如需改用其它 OpenAI 兼容视觉网关，可单独覆盖：

```dotenv
VISION_API_BASE=https://your-gateway/v1
VISION_API_KEY=sk-...
VISION_MODEL=模型名称
```

`VISION_API_BASE` 会自动补 `/chat/completions`。未配置任何视觉密钥时，识图接口返回 503，但上传、关联、手动入库仍可正常使用。

识图结果包含 `color_family` 字段。模型返回「深蓝色」「银灰」「米白」等描述时，后端会收敛到固定色系（蓝色 / 灰色 / 白色）；多色或花纹识别为「彩色」，无法判断时为「其他」。前端识图页会自动填充色系，保存物品时一并入库。

### 多物品识别（可选）

「多物品识别」会检测并裁切一张照片中的多件物品，逐件交给视觉模型识别，选择后可以批量入库。桌面后台在「图片识物」页选择单物品或多物品识别后上传，iOS 可直接拍照或从相册选择。多物品识别保留大图供检测和裁切。

安装可选依赖（会一并安装 `ultralytics` 与 CPU 版 `torch`）：

```bash
cd backend
pip install -r requirements-yolo.txt
```

首次识别会自动下载 `yoloe-11l-seg.pt`（约 68MB）与 CLIP 文本编码器（约 340MB）到 `backend/weights/`，之后无需重复下载。Apple Silicon 会自动使用 MPS 推理（M4 上 1280 分辨率约 0.2 秒/张）。模型越大越准：`yoloe-11m-seg.pt` 更快，`yoloe-11x-seg.pt` 最准。**mask 只用于生成一张白底「识别图」交给视觉模型；保存和展示的缩略图始终是原图直接裁切。** 可用 `YOLO_CLASSES` 按自己的收纳场景调整开放词汇类别（英文，逗号分隔）：

```dotenv
# 常见家居/收纳/洗漱物品，含罐子、药瓶、药盒、药板、剃须刀、洗漱瓶等
YOLO_CLASSES=bottle, jar, can, box, container, basket, bag, cup, bowl, plate, book, notebook, pen, scissors, tape, stapler, ruler, glue, calculator, remote, cell phone, tablet, laptop, keyboard, computer mouse, computer monitor, television, speaker, printer, router, game controller, camera, microphone, tripod, usb drive, external hard drive, power strip, charger, cable, power bank, headphones, key, wallet, umbrella, glasses, watch, towel, clothes, shoe, hat, toy, medicine bottle, medicine box, pill, blister pack, band-aid, ointment tube, cotton swab, thermometer, face mask, first aid kit, cosmetic bottle, perfume, toothbrush, toothpaste, soap, shampoo, tissue, snack, chopsticks, spoon, fork, knife, desk lamp, electric fan, clock, picture frame, vase, candle, lighter, battery, flashlight, hairdryer, clothes iron, razor, shaving cream, comb, hairbrush, body wash, face wash, hand sanitizer, mouthwash, dental floss, water flosser, deodorant, cotton pad, nail clippers, tweezers, makeup brush, lipstick, sunscreen, mirror, bathroom scale, loofah, soap dish, shower cap, toilet paper, washcloth, toothbrush holder, cosmetic bag
YOLO_CONFIDENCE=0.35
# 多物品照片物品小且密集，1280 比 640 明显更准；CPU 慢时可降到 960/640
YOLO_IMAGE_SIZE=1280
YOLO_MAX_OBJECTS=12
# 切割后短边小于该像素的物品会被忽略
YOLO_MIN_CROP_SIDE=64
# 裁切向外扩展 6%，避免切掉物体边缘
YOLO_CROP_PADDING=0.06
# 未入库的裁切图保留时间（分钟），过期自动删除
YOLO_TEMP_TTL_MINUTES=60
# mask 只用于识别图；保存的缩略图始终是原图直接裁切
YOLO_USE_MASK=true
YOLO_MASK_CUTOUT=true
# 留空自动使用 mps（Apple Silicon）；也可显式写 cpu / mps
YOLO_DEVICE=
```

检测结果中的类别会映射为中文展示（如 `jar` → 罐子、`medicine bottle` → 药瓶），未收录的类别保留英文。每件物品入库时使用**裁切后的图片**作为主图缩略图。未入库的裁切图不会出现在图片库：离开页面、重新检测或取消勾选时会立即删除，异常退出时由 `YOLO_TEMP_TTL_MINUTES` 兜底清理。

相关接口：`POST /api/photos/<id>/detect` 返回裁切后的照片记录与类别/置信度；`POST /api/items/batch` 一次创建多件物品，逐条校验、单条失败不影响其它条目。未安装依赖时检测接口返回 503，拍照识物的其它功能不受影响。

### 以图找相似

识图完成后，后端会把视觉模型返回的名称、描述、分类、标签与图中文字拼成查询文本，与库中已有物品做本地文本匹配（不额外消耗模型调用）：

- 中文按二元组、英文/数字按单词切分，并过滤「一个」「物品」等无区分度的泛化词。
- 字段权重：名称 3.0、标签 2.0、分类 1.5、描述 1.0。
- 综合得分：`0.55 × 文本余弦 + 0.25 × 名称相似度 + 0.10 × 标签 Jaccard + 0.10 × 分类命中`，低于 `0.3` 的结果会被丢弃，默认返回前 6 个。
- 每个结果附带 `similarity`（0~1）与 `match_reasons`（如「名称相近」「同分类 · 电子产品」「共同标签：遥控器」）。
- 已关联到某物品的照片，会自动排除该物品本身。

`POST /api/photos/<id>/analyze` 的响应里直接包含 `similar_items`；物品数据变化后，可调用 `POST /api/photos/<id>/similar` 复用已保存的识图结果重新匹配，无需再次调用视觉模型。

```http
POST /api/photos/12/similar
Authorization: Bearer <token>
Content-Type: application/json

{"limit": 6}
```

### 图片管理

后台「图片管理」页面对应文件级接口，与物品关联无关：

```http
GET /api/photos?page=1&page_size=24&q=遥控器&status=attached&sort=newest
```

- `status`：`all`（默认）/ `attached` / `unattached`。
- `sort`：`newest`、`oldest`、`largest`、`smallest`。
- 响应在分页字段之外附带 `summary`：图片总数、总占用空间、未关联数量与占用空间；列表不返回识图全文以减小响应体。
- `GET /api/photos/<id>/file?max_px=100` 按比例限制最长边，`max_px` 可填 1 至 2048，较小的原图不会放大。通过配置的公网域名预览时默认使用 100 像素。
- 下载原图使用 `GET /api/photos/<id>/file?download=1&token=<token>`，响应带 `Content-Disposition: attachment`。
- 批量删除使用 `POST /api/photos/batch-delete`，请求体 `{"ids":[1,2,3]}`（单次最多 200 张）；删除主图时会自动把该物品的下一张照片设为主图，并同步删除磁盘文件。

### 色系

物品的 `color_family` 是可选字符串（最长 20 字），建议值包括黑、白、灰、米、棕、红、橙、黄、绿、青、蓝、紫、粉、彩色、其他。创建/更新物品时传 `color_family` 即可，列表接口支持 `?color_family=黑色` 筛选，搜索关键词也会匹配色系。旧数据库启动时会自动补列（`ALTER TABLE items ADD COLUMN color_family ...`），无需手动迁移。

### 天气

系统启动后会启动一个后台线程，默认每 60 分钟通过 [Open-Meteo](https://open-meteo.com)（免费、无需 API Key）抓取一次天津天气，并把最新结果写入 `weather_snapshots` 表（每个城市一条）。

- AI 对话的系统提示词可用 `{weather}` 占位符，请求前会替换为类似「天津当前晴，气温 20°C，体感 19°C，今日 12~25°C，湿度 40%，降水概率 10%。」的文本。
- AI 也可以直接调用 `get_weather` 工具；缓存缺失或过期时会现场刷新。
- 前端或其他客户端可调用 `GET /api/weather` 读取缓存，`?refresh=1` 强制刷新。

城市、坐标与刷新间隔可通过 `WEATHER_CITY`、`WEATHER_LATITUDE`、`WEATHER_LONGITUDE`、`WEATHER_REFRESH_MINUTES` 调整。

### AI 提示词

后台「AI 提示词」页（`/ai/prompts`）可以编辑两套提示词：

- **AI 对话系统提示词**：控制助手如何理解需求、调用工具、补全分类/标签/色系以及组织回复。支持 `{today}`（当天日期）与 `{weather}`（系统缓存的天津天气）占位符，会在每次请求前自动替换。
- **拍照识图提示词**：控制视觉模型输出的 JSON 字段与判断规则。默认要求输出 `name`、`description`、`category`、`tags`、`quantity`、`color_family`、`location_hint`、`confidence`、`raw_text`。

保存的内容写入 `ai_prompts` 表（`key` 为 `chat` / `vision`），下次请求立即读取，无需重启服务；未保存时回退到代码内置默认值。恢复默认会删除对应覆盖记录。

```http
GET  /api/ai/prompts
PUT  /api/ai/prompts/chat        {"content":"新的系统提示词……"}
POST /api/ai/prompts/chat/reset
POST /api/ai/prompts/vision/reset
```

`GET /api/ai/prompts` 返回每个提示词的 `content`、`default_content`、`is_custom`、`updated_at` 与长度上限；`PUT` 的内容需为 20～20000 字符，未知 key 返回 404。

## Token 统计与会话

每次 `POST /api/ai/chat` 的响应都包含本轮与整个会话的 token 统计：

```json
{
  "usage": {
    "input_tokens": 13855,
    "output_tokens": 212,
    "total_tokens": 14067,
    "llm_calls": 3,
    "steps": [
      {"input_tokens": 4521, "output_tokens": 62, "total_tokens": 4583}
    ]
  },
  "session_usage": {"input_tokens": 28612, "output_tokens": 447, "total_tokens": 29059, "llm_calls": 6}
}
```

- 每次工具调用循环中的模型请求都会读取 LangChain 的 `usage_metadata`（兼容 `response_metadata.token_usage`），累加到本轮统计。
- `tool_calls` 中每一项额外带有 `step`（第几轮模型调用）与 `usage`（该轮消耗），方便定位 token 主要花在哪一步。
- 历史消息通过 `GET /api/ai/sessions/<id>/messages` 返回，assistant 消息上的 `usage` 即该轮统计。
- `GET /api/ai/sessions` 返回会话列表：标题（首条用户消息）、预览、消息数、创建/更新时间与累计 token。
- `DELETE /api/ai/sessions/<id>` 删除该会话的全部消息；前端「新建会话」只是切换到新的 `session_id`，不会删除旧会话。
- 旧数据库启动时会自动执行 `ALTER TABLE ai_messages ADD COLUMN usage ...`，历史消息的 token 记为 0，不影响继续使用。

## AI 工具（29 个）

| 领域 | 工具 |
| --- | --- |
| 房间 | `list_rooms`、`create_room`、`update_room`、`delete_room` |
| 容器 | `list_containers`、`create_container`、`update_container`、`move_container`、`delete_container` |
| 物品 | `search_items`、`get_item`、`create_item`、`update_item`、`move_item`、`set_item_tags`、`delete_item`、`list_item_photos` |
| 分类 | `list_categories`、`create_category`、`update_category`、`delete_category` |
| 标签 | `list_tags`、`create_tag`、`update_tag`、`delete_tag` |
| 照片 / AI | `recognize_photo` |
| 查询 | `inventory_overview`、`global_search` |
| 天气 | `get_weather` |

工具统一返回 JSON：成功 `{"ok":true,"data":...}`，失败 `{"ok":false,"error":"...","status":409}`。删除类工具必须传 `confirm=true`。AI 产生的写操作日志 `source` 为 `ai`，后台操作则为 `api`。

## API 概览

统一响应：`{"code":0,"message":"ok","data":...}`；错误时 HTTP 状态码与 `code` 一致，`data` 可为 `null` 或候选列表。分页数据位于 `data.items/total/page/page_size`。

除 `POST /api/auth/login` 与 `GET /api/health` 外，所有接口都需要 Token：

```http
Authorization: Bearer <token>
```

图片文件还支持 `?token=<token>` 便于 `<img src>` 直接加载。

| 模块 | 接口 |
| --- | --- |
| 认证 | `POST /api/auth/login`、`GET /api/auth/me`、`POST /api/auth/change-password` |
| 房间 | `GET/POST /api/rooms`、`GET/PUT/DELETE /api/rooms/<id>`、`GET /api/rooms/<id>/tree` |
| 容器 | `GET/POST /api/containers`、`GET/PUT/DELETE /api/containers/<id>`、`GET /api/containers/tree`、`POST /api/containers/<id>/move` |
| 物品 | `GET/POST /api/items`、`GET/PUT/DELETE /api/items/<id>`、`POST /api/items/<id>/move` |
| 分类 | `GET/POST /api/categories`、`PUT/DELETE /api/categories/<id>` |
| 标签 | `GET/POST /api/tags`、`PUT/DELETE /api/tags/<id>` |
| 照片 | `POST /api/photos`（multipart）、`GET /api/photos`（分页；带 `item_id` 时返回数组）、`GET /api/photos/<id>/file`（`download=1` 强制下载）、`POST /api/photos/<id>/attach`、`POST /api/photos/<id>/primary`、`DELETE /api/photos/<id>`、`POST /api/photos/batch-delete`、`POST /api/photos/<id>/analyze`、`POST /api/photos/<id>/similar` |
| AI | `POST /api/ai/chat`、`GET /api/ai/status`、`GET /api/ai/tools`、`GET /api/ai/sessions`、`GET /api/ai/sessions/<id>/messages`、`DELETE /api/ai/sessions/<id>`、`GET /api/ai/prompts`、`PUT /api/ai/prompts/<key>`、`POST /api/ai/prompts/<key>/reset` |
| 天气 | `GET /api/weather`（`?refresh=1` 强制刷新） |
| 其它 | `GET /api/stats/overview`、`GET /api/search?q=`、`GET /api/logs`、`GET /api/health` |

### 示例

登录：

```bash
curl -X POST http://127.0.0.1:5555/api/auth/login \
  -H "Content-Type: application/json" \
  -d '{"username":"admin","password":"实际设置的强密码"}'
```

创建物品（可直接用名称解析房间、容器路径、分类和标签）：

```bash
curl -X POST http://127.0.0.1:5555/api/items \
  -H "Authorization: Bearer $TOKEN" \
  -H "Content-Type: application/json" \
  -d '{
    "name": "电视遥控器",
    "room_name": "客厅",
    "container_path": "电视柜/上层抽屉",
    "category_name": "电子产品",
    "tag_names": ["常用"],
    "quantity": 1
  }'
```

AI 对话：

```bash
curl -X POST http://127.0.0.1:5555/api/ai/chat \
  -H "Authorization: Bearer $TOKEN" \
  -H "Content-Type: application/json" \
  -d '{"message":"把电视遥控器放到卧室/衣柜/顶部收纳盒"}'
```

响应包含 `session_id`、`reply`、`tool_calls`（每一步的工具名、参数和结果）与 `cards`（从工具结果提取的物品卡片，最多 8 张）。`reply` 为 Markdown 文本；带上同一个 `session_id` 可继续多轮对话，历史消息也会返回对应的 `cards`。

## 数据模型与删除策略

- `Room 1—N Container`，`Container.parent_id` 自关联实现多级嵌套。
- `Item` 通过 `room_id`、`container_id` 定位，通过 `category_id` 关联唯一分类，通过 `item_tags` 关联多个标签。
- `Item.purchase_date`、`production_date`、`valid_period`、`expiry_date` 均为可选文本字段：日期统一 `YYYY-MM-DD`，空字符串表示未填写。
- `WeatherSnapshot` 按城市保存最近一次天气抓取结果，供 AI 提示词注入与 `GET /api/weather` 使用。
- `Photo.item_id` 可空：照片可以先上传、后关联；删除物品时级联删除照片记录并清理磁盘文件。
- 删除房间：房间内必须没有容器和物品，否则返回 409。
- 删除容器：必须没有子容器和物品，否则返回 409。
- 删除分类：该分类下物品变为未分类，分类本身删除。
- 删除标签：自动从所有物品上解绑。
- 移动容器：整棵子树及其中的物品一起迁移房间。
- 所有写操作都会写入 `operation_logs`，可在后台「操作日志」查看。

## 图片存储

- 仅接受 JPG / PNG / WEBP / GIF（使用 Pillow 实际解码校验，不信任扩展名）。
- 文件名使用 UUID，按 `uploads/YYYY/MM/` 分目录。
- 数据库保存相对路径，下载时校验路径必须位于上传目录内，防止目录穿越。
- 单张图片默认上限 20MB，可通过 `MAX_UPLOAD_MB` 调整。
- 图片下载需要 Token；前端通过 `photoUrl()` 自动拼接 `?token=`。

## 生产部署

### 仅本机访问（Flask 托管前端）

```bash
cd frontend
npm run build

cd ../backend
# .env 中设置：
#   SERVE_FRONTEND=true
#   AUTO_CREATE_DB=false
#   FLASK_DEBUG=false
pip install waitress
waitress-serve --host 127.0.0.1 --port 5555 run:local_app
```

在服务器本机访问 `http://127.0.0.1:5555`。

### 本机管理后台与 iPhone API 分开

- Flask 设置 `SERVE_FRONTEND=false`，供 iPhone 访问 API。
- `python run.py` 同时启动供 iPhone 使用的 `5555` 和仅本机可访问的管理端口 `127.0.0.1:5556`。使用 `npm run dev` 或构建后运行 `npm run preview` 打开管理后台。
- 公网访问时将 HTTPS 转发指向 Flask 的 API 端口，并设置独立的 `SECRET_KEY`、`JWT_SECRET` 与管理员密码。
- 在 `CORS_ORIGINS` 中填写前端域名。

## 测试

```bash
cd backend
pip install -r requirements-dev.txt
python -m pytest -q
```

测试使用临时 SQLite 与临时上传目录，不会污染开发数据。覆盖认证、房间/容器/物品 CRUD、色系属性、照片上传与主图切换、图片库分页与批量删除、AI 工具调用、AI 对话循环、token 统计与会话管理、提示词编辑与恢复默认、识图结果解析与色系归一化、识图后的相似物品匹配等。

## CodeGraph

安装 CodeGraph CLI 后，在新检出的仓库根目录初始化整仓及三个子项目的索引。

```bash
for directory in . backend frontend guiwei-ios; do
  (cd "$directory" && codegraph init --yes) || break
done
```

从仓库根目录启动 Codex 时，`.codex/config.toml` 注册的 CodeGraph MCP 默认检索整仓。可在工具参数 `projectPath` 中传入子项目的绝对路径，检索对应的独立索引。

## 常见问题

- **AI 对话返回 503**：未配置 `DEEPSEEK_API_KEY`。
- **识图返回 503**：未配置 `DEEPSEEK_API_KEY`，且 `VISION_API_KEY` 也为空。`deepseek-flash` 已支持图片，通常只需填写 DeepSeek 密钥。
- **上传返回 413**：图片超过 `MAX_UPLOAD_MB`。
- **桌面后台**支持上传 JPG、PNG、WEBP 和 GIF。上传 HEIC 前需转换格式。
- **图片打不开**：图片接口需要 Token，确认 URL 带 `?token=` 或请求头。
- **忘记管理员密码**：在 backend 目录执行 `python -m flask --app run.py reset-password --username admin --password 新密码`。
- **没有管理员账号**：执行 `python -m flask --app run.py create-admin --username admin --password 新密码`，或在 `.env` 设置后重启。

## 安全建议

- 不要提交 `.env`、数据库、上传目录（已在 `.gitignore` 中忽略）。
- 首次登录后修改默认密码；生产环境关闭 `AUTO_BOOTSTRAP_ADMIN`。
- 使用 HTTPS；若由 Nginx 终止 TLS，Flask 仅监听内网地址。
- 定期备份 `backend/instance/guiwei.db` 与 `backend/uploads/`。
