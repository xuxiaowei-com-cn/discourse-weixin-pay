# discourse-weixin-pay

Discourse 的**微信支付 APP 支付**插件：APP 下单、查单、微信异步通知、管理员退款、历史记录查询，
以及支付成功后的 Discourse 群组发放。

- 前端（APP）在另一个仓库；本插件只提供服务端能力。
- 入口只在非华为 Android 侧载包显示；Google Play 安装来源、华为安卓、华为鸿蒙、iOS 不显示。
- 微信支付需要先登录默认域名 `www.xuxiaowei.com.cn` 的账号；订单绑定该论坛用户。
- 金额单位全部是**分**，当前商品 `io.xuxiaowei.www.lifetime` = 4800（¥48.00）。

## 安装

把插件放到 Discourse 的 `plugins/discourse-weixin-pay`（或 Docker 挂载），重启后到后台
「插件 → 微信支付」或 `/admin/plugins/discourse-weixin-pay/weixin-pay`。

本地 Docker 部署的挂载示例：

```yaml
- ../../../cnb.cool/xuxiaowei.com.cn/discourse-weixin-pay:/var/www/discourse/plugins/discourse-weixin-pay
```

## 设置

在 `/admin/site_settings/category/plugins` 或插件页的「设置」里填写：

| 设置 | 说明 |
|--|--|
| `weixin_pay_enabled` | 总开关，默认关闭 |
| `weixin_pay_app_id` | 微信开放平台**移动应用** AppID（不是公众号 / 小程序 AppID） |
| `weixin_pay_mch_id` | 商户号 |
| `weixin_pay_merchant_serial_no` | 商户 API 证书序列号 |
| `weixin_pay_merchant_private_key` | 商户 API 证书私钥 PEM（secret） |
| `weixin_pay_api_v3_key` | APIv3 密钥，32 字节（secret） |
| `weixin_pay_wechatpay_public_key_id` | 微信支付公钥 ID（`PUB_KEY_ID_...`） |
| `weixin_pay_wechatpay_public_key` | 微信支付公钥 PEM |
| `weixin_pay_wechatpay_platform_certificates` | 微信支付平台证书 PEM（可多个），按 `Wechatpay-Serial` 匹配 |
| `weixin_pay_notify_base_url` | 可选，覆盖回调地址的站点前缀（默认 `Discourse.base_url`） |
| `weixin_pay_order_expire_minutes` | 微信订单支付截止时间（5–900 分钟，默认 30） |
| `weixin_pay_pm_on_paid` | 支付成功时由系统账号给用户发私信（默认开启） |
| `weixin_pay_pm_on_grant` | 首次发放成功时由系统账号给用户发私信（默认开启） |
| `weixin_pay_pm_on_regrant` | 重新发放成功时由系统账号给用户发私信（默认开启） |
| `weixin_pay_pm_on_refund` | 退款成功时由系统账号给用户发私信（默认开启） |

回调地址是 **`<站点前缀>/weixin-pay/notify`**，必须是外网可访问的 HTTPS 地址，不能带查询参数。
微信支付公钥与平台证书二选一（或同时配置：按 `Wechatpay-Serial` 选择）。**AppSecret 不参与 APP 支付**，
不需要填写；商户私钥、APIv3 密钥只保存在站点设置里，绝不会写入日志或接口日志表。

## 商品与群组

后台「微信支付 → 商品」可以新增和编辑商品。点「新增商品」后填写：

- `code`（商品编码；下单时作为 `product_code` 使用，创建后不可修改）
- `name` / `description`（description 会显示在微信账单）
- `amount_total`（分；后台以「元」输入）
- `enabled`
- `position`
- **`grant_group_name`：发放群组，从 Discourse 已有群组中选择**。代码里不写死群组名；
  迁移只创建这个商品并置为未启用，等管理员选择群组后再启用。

当前初始商品：

| 字段 | 值 |
|--|--|
| code | `io.xuxiaowei.www.lifetime` |
| name | 论坛坞 Pro |
| description | 论坛坞 Pro 永久解锁 |
| amount_total | 4800（¥48.00） |
| currency | CNY |

支付成功 → `discourse_weixin_pay_grants` 创建发放流水 → 把用户加进商品配置的群组。
下单前已经在群里时记 `was_group_member_before=true`；**全额退款成功**只移出「下单前不是成员、确实由
这笔付款加进去」的用户，部分退款不动群组。群组不存在 / 加群失败时订单仍为 `paid`，grant 为
`failed` 并保留 `last_error`，管理员可在订单详情里「重试发放」，`RetryGrants` 也会每 10 分钟重试。

## APP 接口

除微信回调外都需要已登录（默认域名的 `User-Api-Key`）；APP 显式用默认域名账号的密钥请求，不受匿名开关影响。
路径带 `.json`。所有请求由 Discourse API key 鉴权，`User-Api-Key` 的 `read` / `write` scope 即可。

| 方法 | 路径 | 说明 |
|--|--|--|
| GET | `/weixin-pay/products.json` | 已启用商品列表（code / name / description / amount_total / amount_text / currency / position / grant_group_name） |
| POST | `/weixin-pay/orders.json` | `product_code`、`client_environment`（JSON 字符串）；返回 `{ order, wechat_pay }`，`wechat_pay` 是 APP 调起支付参数 |
| GET | `/weixin-pay/orders.json` | 当前用户自己的订单（分页 `page` / `per_page`） |
| GET | `/weixin-pay/orders/{out_trade_no}.json` | 自己的订单详情；pending 时附新的 `wechat_pay` |
| POST | `/weixin-pay/orders/{out_trade_no}/refresh.json` | 向微信查单并同步（支付成功也驱动群组发放），返回 `{ order }` |
| POST | `/weixin-pay/orders/{out_trade_no}/report.json` | APP 上报 `result / err_code / err_str / raw_payload`；只留档，不改订单状态 |
| GET | `/weixin-pay/entitlement.json` | `{ granted, entitlements }`；按已支付且未全额退款的订单 |

`client_environment` 建议：`platform`（`android` / `harmonyos` / `ios`）、`channel`（`google_play` /
`other`）、`installer`（Android installer 包名）、`manufacturer`、`brand`、`model`、`os_version`、
`app_version`、`app_build`、`app_id`。服务端对以下情况直接拒绝下单（`422 { error: "blocked", reason }`）：

- `platform = ios`（`reason=ios`）或 `harmonyos`（`harmonyos`）；
- `channel = google_play` 或 `installer = com.android.vending`（`google_play`）；
- `channel = huawei_app_gallery` 或 manufacturer / brand 含 `huawei`（`huawei_android`）。

> 这些值来自客户端，只能防误用、不能作为安全边界。真正「不显示入口」在 APP 端按安装来源与品牌判断。

### 下单

`POST /weixin-pay/orders.json`：

1. 校验登录、插件开关、商品和用户环境；
2. 已有未全额退款的已支付订单时返回 `422 blocked: already_purchased`；
3. 复用未过期、同商品、同金额的 pending 订单（不重复向微信下单）；否则新建订单并调
   `POST https://api.mch.weixin.qq.com/v3/pay/transactions/app`；
4. 微信返回 `prepay_id`，服务端用商户私钥签 `app_id / partner_id / prepay_id / package_value /
   nonce_str / time_stamp / sign` 返回。**商户私钥永远不下发给 APP**。

`wechat_pay` 字段对应微信 OpenSDK `PayReq`：

| JSON 字段 | 微信 PayReq 字段 |
|--|--|
| `app_id` | `appId` |
| `partner_id` | `partnerId` |
| `prepay_id` | `prepayId` |
| `package_value` | `packageValue`（`Sign=WXPay`） |
| `nonce_str` | `nonceStr` |
| `time_stamp` | `timeStamp` |
| `sign` | `sign` |

### 支付结果

- APP onResp → `report.json`：始终只记录到 `discourse_weixin_pay_client_reports`，**不改变订单状态**。
- 微信异步通知 → `POST /weixin-pay/notify`：验签（`Wechatpay-Timestamp` 在 ±300 秒内、`Wechatpay-Nonce`、
  `Wechatpay-Signature`、`Wechatpay-Serial`）→ AES-256-GCM 解密 → 校验 appid / mchid / out_trade_no /
  trade_type=APP / 金额 / 币种 → 才把订单置为 `paid` 并发放群组权益。
- `GET /weixin-pay/orders/{out_trade_no}/refresh.json` 主动向微信查单，作为通知丢失时的兜底；同样要校验金额等。

订单状态：`created` → `pending` → `paid`；另有 `closed` / `failed`。
退款状态：`pending` / `processing` / `success` / `abnormal` / `closed` / `failed`。
`orders.refund_state`：`none` / `processing` / `partial` / `full`。

## 微信异步通知

`POST /weixin-pay/notify` 是唯一的匿名入口（`NotifyController < ActionController::Base`）：

- 先落 `discourse_weixin_pay_notifications`：完整 `raw_body`（原文）、`Wechatpay-*` 请求头、请求头 JSON、
  来源 IP；解析信封后写入 `event_type`、`notification_id` 等；
- 验签失败：`signature_valid=false`，回 4xx（不处理业务）；
- 解密（`resource.ciphertext / nonce / associated_data`）：同时保存 `decrypted_body`（原文）和
  `decrypted_payload`（jsonb）；失败也保留记录；
- 事件处理：`TRANSACTION.SUCCESS` → 订单；`REFUND.SUCCESS / REFUND.ABNORMAL / REFUND.CLOSED` → 退款；
  未知类型记 `ignored`；
- 每次回调（包括微信重试）都单独一行；相同 `notification_id` 不设唯一约束。重复通知记 `duplicate`，
  状态幂等：不会重复发放或重复计入退款；
- 验签通过的业务校验失败（金额不对、找不到订单等）也回 200（说明微信不必再重试），
  `processing_status=failed`、`processing_error` 写明原因供后台排查；只有内部错误才回 5xx 触发重试；
- `response_status` / `response_body` / `processed_at` 都留档。

## 退款（仅管理员）

后台订单详情里的「管理员退款」：输入金额（元）与原因 → `POST /admin/plugins/discourse-weixin-pay/api/refunds.json`。

- 只允许 `current_user.admin?`（不含版主）；`refunds.operator_id / operator_username / operator_ip /
  operator_user_agent / operator_headers` 全部记录；
- 支持**全额与多次部分退款**；`OrderService.refundable_amount` 按「订单总额 − 待处理/处理中/成功/异常退款」
  计算可退余额，超退会被拒绝；
- 退款金额来自后台请求，服务端再校验不超过可退余额；不信任客户端提供的已有退款数据；
- 每次申请生成唯一 `out_refund_no`。失败重试必须**沿用原 `out_refund_no`**（`POST .../refunds/:id/retry`）；
  请求 `query` 查退款；
- 退款成功（同步响应或 `REFUND.SUCCESS` 通知）才更新 `refunded_amount` / `refund_state`；
  全额退款成功才撤销群组（规则见上）；
- 微信接口错误码 / 信息写入 `error_code` / `error_message`；请求与响应原文在 `discourse_weixin_pay_api_logs`。
- 创建退款的同步请求遇到连接中断、超时、3xx、微信返回 5xx / 408，或收到 2xx 但响应无法解码 /
  解析（包括响应缺少退款状态）时，微信可能已经受理：退款保留 `pending`、订单显示退款中，等待
  异步通知或查询确认；只有明确的 4xx（不含 408）才标记失败并报错。
- 微信接口请求显式使用 `Accept-Encoding: identity`，避免 Ruby Net::HTTP 自动解压个别响应中
  错误的 gzip / deflate 标记而触发 `Zlib::DataError: incorrect header check`；若服务端仍返回压缩
  响应则在插件内手动解压，解压或 JSON 解析失败时按上面的「结果不确定」处理。
- 退款全链路日志：管理员发起 / 重试 / 查询退款时，接口的操作人、请求参数、响应 JSON 与异常写入
  Discourse 应用日志；调用微信退款 / 退款查询时，请求方法、URL、请求体与过滤凭证后的请求头、
  响应状态、响应头、响应体、Request-ID、耗时和错误信息也写入应用日志（请求签名头仍完整保留在
  `discourse_weixin_pay_api_logs`）；入站请求头只保留 HTTP 头并过滤 Cookie / CSRF / User API Key
  等凭证；微信退款异步通知会记录请求头、原文、解密内容、处理结果和响应。

## 用户私信

四个事件各有一个站点设置开关，开启后由 Discourse 系统账号（`Discourse.system_user`）向购买用户发送
系统私信，正文按收件人的界面语言显示：

- **支付成功**（`weixin_pay_pm_on_paid`）：订单第一次变成 `paid`；
- **发放**（`weixin_pay_pm_on_grant`）：权益第一次成功发放（`grant.status=active`）；
- **重新发放**（`weixin_pay_pm_on_regrant`）：之前已经尝试过的发放（例如失败后由管理员重试或
  `RetryGrants` 自动重试）成功变为 `active`；
- **退款**（`weixin_pay_pm_on_refund`）：任一笔退款第一次变成 `success`，包括多次部分退款；
  全额退款时同时按上面的规则撤销群组。

只在状态真正变化的那一次发送：微信重复通知、手动查单、查询退款、重复调用退款结果处理都不会重复发信。
支付成功与发放是两个独立事件，两个开关都开启时，一笔立即发放成功的订单会收到两条系统私信。
发放 / 重新发放私信里的群组名是链接，指向站点内的群组页面（`/g/<群组名>`，绝对地址）。
退款私信包含退款原因；管理员未填写原因时显示「—」。
发送失败只写应用日志，不回滚订单 / 发放 / 退款结果，也不会自动重试；管理员可以在站点设置里关闭对应开关。

## 后台页面

`/admin/plugins/discourse-weixin-pay/weixin-pay`（「插件 → 微信支付」）。页签：

后台侧边栏图标与 `discourse-weixin-login` 相同，使用本插件注册的 `weixin` SVG（`svg-icons/weixin.svg`）。

所有列表的「详情」都在被点击的那条记录下方展开，点「关闭」收起。

- **订单**：搜索订单号 / 交易号 / 用户名 / 用户 ID；点击详情查看全部字段（客户端 IP、环境、请求头、支付信息等）；
  管理员可以「查询支付状态」「关闭订单」「重试发放」、退款；只在已支付且还有可退余额时显示退款表单
  （已全额退款或退款处理中占满全部金额时不显示），退款金额默认填入可退余额；
- **异步通知**：事件、处理状态、验签结果；详情里是原文 + 解密后内容 + 请求头；
- **退款**：状态、金额、操作人、IP；可查询 / 重试；
- **客户端上报**：APP onResp 上报；
- **接口日志**：每次调用微信的请求/响应原文、状态、Request-ID、耗时；
- **商品**：价格、描述、发放群组（从 Discourse 群组下拉选择）、启用、排序。

列表中用户 / 操作人是可点击的 `/u/{username}` 链接；所有「搜索」带分页。页面文案在
`config/locales/client.zh_CN.yml` / `client.en.yml` 的 `admin_js.weixin_pay` 下。
搜索框输入纯数字时同时按用户 ID 匹配：订单、退款、客户端上报直接匹配 `user_id`，
通知按关联订单 / 退款归属的用户匹配，接口日志还会匹配 `actor_user_id`。
订单列表的「状态」「退款状态」显示中文彩色徽标；数据库原始值可在订单详情的「原始 JSON」中查看。

订单详情里的「查询支付状态」会主动向微信查单并同步本地订单：微信已支付时补记
`paid` / `paid_at` / `transaction_id` 等字段并触发群组发放；即使支付回调丢失或因服务器异常处理失败，
也可以用它核对并修正支付状态。

后台 API 挂载在 `/admin/plugins/discourse-weixin-pay/api`，全部走 `Admin::AdminController`。

## 数据表

迁移 `db/migrate/20261227150000_create_discourse_weixin_pay_tables.rb` 建 7 张表（前缀 `discourse_weixin_pay_`）：

| 表 | 内容 |
|--|--|
| `products` | 商品：code、name、description、amount_total（分）、currency、grant_group_name、enabled、position |
| `orders` | 订单：用户、商品快照、out_trade_no、金额、status、trade_state、transaction_id、prepay_id、time_expire、paid_at、notified_at、closed_at、payer_openid、bank_type、amount_payer_total、refunded_amount、refund_state、attach、client_ip、user_agent、request_headers / request_body、client_platform / client_channel / client_environment |
| `notifications` | 微信异步通知：notification_id、event_type、summary、wechat_created_at、appid / mchid、order_id / refund_id、out_trade_no / transaction_id / out_refund_no / wechat_refund_id、trade_type / trade_state / refund_status / success_time、header_timestamp / header_nonce / header_serial / header_signature、raw_body、resource_ciphertext / resource_nonce / resource_associated_data、decrypted_body、decrypted_payload、signature_valid、decryption_valid、processing_status / processing_error、response_status / response_body、remote_ip、request_headers、processed_at |
| `refunds` | 退款：order_id / user_id / operator_id / operator_username、out_refund_no、out_trade_no、transaction_id、wechat_refund_id、status、amount_refund / amount_total / amount_payer_refund、currency、reason、funds_account、channel、user_received_account、success_time、error_code / error_message、operator_ip / operator_user_agent / operator_headers |
| `api_logs` | 每次微信 API 调用：action、http_method、request_url、request_headers / request_body、response_status / response_headers / response_body、wechat_request_id、error_code / error_message、duration_ms、order_id / refund_id / actor_user_id / actor_ip |
| `client_reports` | APP onResp：user_id、order_id、out_trade_no、result、err_code、err_str、raw_payload、client_ip、user_agent、request_headers |
| `grants` | 发放流水：user_id、order_id、product_id / product_code、group_name、status、was_group_member_before、granted_at、group_added_at、expires_at、attempts、last_error、revoked_at、revoke_reason、revoked_by_refund_id |

服务端还会在应用日志记录，但业务审计全部是以上表；写 `request_headers` 时对入站请求脱敏（去掉
`User-Api-Key` / `Cookie` / `Authorization` / CSRF 等），微信回调的验签头与调微信的签名头保留。

## 微信平台配置要点

- 商户号与「移动应用 AppID」要在微信支付商户平台完成绑定；
- 移动应用要有**微信支付**能力（开放平台 → 移动应用 → 能力专区）；
- 商户 API 证书私钥与证书序列号是下单签名要用的；平台证书 / 微信支付公钥用于通知验签；
- `notify_url` 使用 `https://<默认域名>/weixin-pay/notify`，必须公网可达；
- APP 支付需要 Android 包名 + 签名登记在开放平台（本仓库已有微信登录 SDK 的登记，微信支付沿用同一移动应用）；
- AppSecret 不用于支付，不要填到本插件。

## 验证（开发用）

本地 Docker（`discourse-web` 容器）中：

```bash
docker exec discourse-web bash -lc 'cd /var/www/discourse && RAILS_ENV=production bundle exec rails runner \
  "puts DiscourseWeixinPay::Config.missing_settings.inspect"'
```

- `config/settings.yml` 的 secret 值在 DCC 上验证，测试脚本不要打印私钥 / APIv3 key；
- 纯签名、AES-256-GCM、微信通知、订单状态、退款与群组撤销的流程可用临时 RSA 密钥在 Rails runner 中验证（见开发记录）；
- 真实微信 APP 下单已验证可返回 `prepay_id`（并已成功关单）；
- 所有 Ruby 文件通过 `ruby -c`、YAML 通过 `YAML.load_file`；
- 上线前按 `docs/PURCHASE.md` 与 APP 侧验证清单走一遍前台流程。

## 已知边界

- 服务端的环境隐藏只依赖 APP 上报，不能阻止改包；真正的入口显示规则在 APP。
- 群组发放失败不会自动退款；由 `RetryGrants`、订单查询触发的 `GrantService.fulfill` 与后台按钮重试。
- 服务端不做支付宝 / 其它渠道，也不处理商店 IAP 凭证。
- 当前商品只有一个 `io.xuxiaowei.www.lifetime`；`products` 表已为多商品预留。
- 未启用 `discourse-weixin-pay` 时，APP 接口与通知回调都不处理（`NotifyController` 回 503）。
- `pro_weixin_pay_granted` 是 APP 本地权益标记，不等同于支付凭据；真正的支付结果以服务端订单与通知为准。
