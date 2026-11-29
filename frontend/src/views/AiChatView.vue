<script setup>
import { computed, nextTick, onBeforeUnmount, onMounted, reactive, ref } from 'vue'
import { useRouter } from 'vue-router'
import { ElMessage, ElMessageBox } from 'element-plus'
import {
  Box,
  ChatDotRound,
  Delete,
  EditPen,
  Location,
  MagicStick,
  Microphone,
  Plus,
  Promotion,
  Refresh,
  Tools,
} from '@element-plus/icons-vue'
import {
  streamChat,
  streamVoiceChat,
  getAiStatus,
  getSessionMessages,
  getSessions,
  getTools,
  removeSession,
} from '../api/ai'
import { useAuthStore } from '../stores/auth'
import { useVoiceInput } from '../composables/useVoiceInput'
import { formatDate, photoUrl, prettyJson, statusInfo } from '../utils/format'
import MarkdownBody from '../components/MarkdownBody.vue'

const auth = useAuthStore()
const router = useRouter()

const SESSION_KEY = `guiwei_ai_session.${auth.admin?.id ?? auth.adminName}`
const suggestions = [
  '看看我家现在有哪些房间和容器',
  '把「电视遥控器」放到客厅/电视柜/第一层抽屉',
  '帮我盘点一下书房里都有什么',
  '有哪些物品借出去了还没归还？',
  '给所有药品打上「常用」标签',
]

const status = ref(null)
const tools = ref([])
const messages = ref([])
const input = ref('')
const sending = ref(false)
const historyLoading = ref(false)
const toolsVisible = ref(false)
const scrollRef = ref(null)
const sessionId = ref(localStorage.getItem(SESSION_KEY) || '')
const sessionsVisible = ref(false)
const sessions = ref([])
const sessionsLoading = ref(false)
const sessionUsage = ref(emptyUsage())
const userInitial = computed(() => (auth.adminName || '管').slice(0, 1).toUpperCase())
const { voicePhase, startRecording, finishRecording, cancelRecording } = useVoiceInput(sendVoice)
const voiceBusy = computed(() => voicePhase.value !== 'idle')
let activeStream
let scrollFrame

function toggleRecording() {
  if (voicePhase.value === 'recording') {
    finishRecording()
  } else if (status.value && !status.value.speech?.installed) {
    ElMessage.warning('后端尚未启用语音转写，请安装 requirements-voice.txt 后刷新页面')
  } else {
    startRecording(status.value?.speech?.max_seconds)
  }
}

function emptyUsage() {
  return { input_tokens: 0, output_tokens: 0, total_tokens: 0, llm_calls: 0 }
}

function sumUsage(list) {
  const total = emptyUsage()
  for (const usage of list) {
    if (!usage) continue
    total.input_tokens += usage.input_tokens || 0
    total.output_tokens += usage.output_tokens || 0
    total.total_tokens += usage.total_tokens || 0
    total.llm_calls += usage.llm_calls || 0
  }
  return total
}

function formatTokens(value) {
  return Number(value || 0).toLocaleString('zh-CN')
}

async function loadStatus() {
  const [aiStatus, toolList] = await Promise.all([
    getAiStatus().catch(() => null),
    auth.isAdmin ? getTools() : Promise.resolve([]),
  ])
  status.value = aiStatus
  tools.value = toolList
}

async function loadHistory() {
  if (!sessionId.value) return
  historyLoading.value = true
  try {
    const rows = await getSessionMessages(sessionId.value)
    messages.value = rows.map((row) => ({
      role: row.role,
      content: row.content,
      tool_calls: row.tool_trace || [],
      cards: row.cards || [],
      usage: row.usage || null,
    }))
    sessionUsage.value = sumUsage(
      rows.filter((row) => row.role === 'assistant').map((row) => row.usage),
    )
    await scrollToBottom()
  } catch {
    sessionId.value = ''
    localStorage.removeItem(SESSION_KEY)
  } finally {
    historyLoading.value = false
  }
}

async function scrollToBottom() {
  await nextTick()
  const el = scrollRef.value
  if (el) el.scrollTop = el.scrollHeight
}

function rememberSession(id) {
  if (sessionId.value === id) return
  sessionId.value = id
  localStorage.setItem(SESSION_KEY, id)
}

function followStream() {
  if (scrollFrame) return
  scrollFrame = requestAnimationFrame(() => {
    scrollFrame = undefined
    scrollToBottom()
  })
}

async function sendTurn(content, openStream) {
  if (!sessionId.value) rememberSession(crypto.randomUUID())
  const stream = new AbortController()
  activeStream = stream
  const user = reactive({ role: 'user', content, stage: '发送中' })
  const assistant = reactive({ role: 'assistant', content: '' })
  let accepted = false
  let replying = false
  let finished = false
  function showAssistant() {
    if (!replying) {
      messages.value.push(assistant)
      replying = true
    }
  }
  function showError(message) {
    const target = replying ? assistant : user
    target.error = message
    target.stage = replying ? '回复中断' : accepted ? user.stage : '发送失败'
  }
  messages.value.push(user)
  sending.value = true
  followStream()
  try {
    await openStream(sessionId.value, (event) => {
      if (finished || activeStream !== stream) return
      switch (event.type) {
        case 'sent':
          accepted = true
          user.stage = '已发送'
          rememberSession(event.session_id)
          break
        case 'parsing':
          user.stage = '已发送 · 正在解析'
          break
        case 'parsed':
          user.stage = '已发送 · 解析成功'
          user.content = event.text
          break
        case 'parse_failed':
          user.stage = '已发送 · 解析失败'
          showError(event.message)
          finished = true
          break
        case 'thinking':
        case 'working':
          showAssistant()
          assistant.stage = event.type === 'working' ? '正在查询或处理数据' : '正在回复'
          if (event.type === 'working') assistant.content = ''
          break
        case 'delta':
          showAssistant()
          assistant.content += event.text
          break
        case 'done':
          showAssistant()
          Object.assign(assistant, {
            content: event.chat.reply,
            tool_calls: event.chat.tool_calls,
            cards: event.chat.cards,
            usage: event.chat.usage,
            stage: '',
          })
          rememberSession(event.chat.session_id)
          sessionUsage.value = event.chat.session_usage
          finished = true
          break
        case 'error':
          showError(event.message)
          finished = true
          break
      }
      followStream()
    }, stream.signal)
    if (!finished) showError('连接中断，可稍后在会话记录中查看处理结果。')
  } catch (error) {
    if (!stream.signal.aborted) showError(accepted ? '连接中断，可稍后在会话记录中查看处理结果。' : error.message)
  } finally {
    if (activeStream === stream) {
      activeStream = undefined
      sending.value = false
      followStream()
    }
  }
}

function sendVoice(audio, filename) {
  if (sending.value) return
  return sendTurn('语音消息', (id, event, signal) => streamVoiceChat(audio, filename, id, event, signal))
}

function send(text) {
  const message = (text ?? input.value).trim()
  if (!message || sending.value || voiceBusy.value) return
  if (status.value && !status.value.chat_configured) {
    ElMessage.warning(auth.isAdmin ? '尚未配置 DeepSeek' : '助手暂时不可用，请稍后再试。')
    return
  }
  input.value = ''
  return sendTurn(message, (id, event, signal) => streamChat({ message, session_id: id }, event, signal))
}

async function newSession() {
  if (sending.value || voiceBusy.value) return
  if (messages.value.length) {
    try {
      await ElMessageBox.confirm(
        '开始新会话后，当前对话将不再显示（历史仍保留在服务端）。',
        '新会话',
        {
          type: 'warning',
          confirmButtonText: '开始新会话',
          cancelButtonText: '取消',
        },
      )
    } catch {
      return
    }
  }
  messages.value = []
  sessionId.value = ''
  sessionUsage.value = emptyUsage()
  localStorage.removeItem(SESSION_KEY)
  input.value = ''
  sessionsVisible.value = false
}

async function loadSessions() {
  sessionsLoading.value = true
  try {
    sessions.value = await getSessions()
  } finally {
    sessionsLoading.value = false
  }
}

function openSessions() {
  sessionsVisible.value = true
  loadSessions()
}

async function openSession(session) {
  if (sending.value || voiceBusy.value) return
  sessionsVisible.value = false
  if (session.session_id === sessionId.value && messages.value.length) return
  sessionId.value = session.session_id
  localStorage.setItem(SESSION_KEY, session.session_id)
  await loadHistory()
}

async function deleteSession(session) {
  await ElMessageBox.confirm(
    `删除会话「${session.title}」及其全部消息？该操作无法恢复。`,
    '删除会话',
    { type: 'warning', confirmButtonText: '删除', cancelButtonText: '取消' },
  )
  await removeSession(session.session_id)
  ElMessage.success('会话已删除')
  sessions.value = sessions.value.filter(
    (item) => item.session_id !== session.session_id,
  )
  if (session.session_id === sessionId.value) {
    messages.value = []
    sessionId.value = ''
    sessionUsage.value = emptyUsage()
    localStorage.removeItem(SESSION_KEY)
  }
}

function toolOk(call) {
  return !(call?.result && call.result.ok === false)
}

/** 折叠头部只保留数量信息，失败时补充失败个数。 */
function traceSummary(calls) {
  const failed = calls.filter((call) => !toolOk(call)).length
  return failed ? `${failed} 个失败` : '全部成功'
}

onMounted(async () => {
  await loadStatus()
  await loadHistory()
  await scrollToBottom()
})

onBeforeUnmount(() => {
  activeStream?.abort()
  activeStream = undefined
  if (scrollFrame) cancelAnimationFrame(scrollFrame)
})
</script>

<template>
  <div class="page chat-page">
    <div class="page-head">
      <div>
        <h1 class="page-title">AI 收纳助手</h1>
        <p class="page-sub">用自然语言完成查询、归类、移动与盘点，所有操作都会真实落库</p>
      </div>
      <div class="toolbar">
        <el-tag v-if="status" size="small" :type="status.chat_configured ? 'success' : 'info'" effect="plain">
          {{ status.chat_configured ? (auth.isAdmin ? status.model || 'DeepSeek' : '可用') : '暂不可用' }}
        </el-tag>
        <el-tooltip
          v-if="auth.isAdmin && sessionUsage.total_tokens"
          placement="bottom"
          :content="`输入 ${formatTokens(sessionUsage.input_tokens)} · 输出 ${formatTokens(sessionUsage.output_tokens)} · ${sessionUsage.llm_calls} 次模型调用`"
        >
          <el-tag size="small" type="info" effect="plain">
            本会话 {{ formatTokens(sessionUsage.total_tokens) }} tokens
          </el-tag>
        </el-tooltip>
        <el-button :icon="ChatDotRound" :disabled="sending || voiceBusy" @click="openSessions">会话</el-button>
        <el-button v-if="auth.isAdmin" :icon="Tools" @click="toolsVisible = true">可用工具 {{ tools.length }}</el-button>
        <el-button v-if="auth.isAdmin" :icon="EditPen" @click="router.push('/ai/prompts')">提示词</el-button>
        <el-button type="primary" plain :icon="Plus" :disabled="sending || voiceBusy" @click="newSession">新建会话</el-button>
      </div>
    </div>

    <el-alert
      v-if="status && !status.chat_configured"
      type="warning"
      show-icon
      :closable="false"
      title="AI 对话尚未启用"
      :description="auth.isAdmin ? '请先在服务端配置 DeepSeek。' : '请稍后再试。'"
    />

    <section class="panel chat-panel" v-loading="historyLoading">
      <div ref="scrollRef" class="chat-scroll">
        <div v-if="!messages.length" class="chat-empty">
          <div class="orb"><el-icon :size="26"><MagicStick /></el-icon></div>
          <h2>今天想整理哪里？</h2>
          <p>可以直接让我找东西、换位置、加分类，或者来一次全屋盘点。</p>
          <div class="suggestions">
            <button
              v-for="item in suggestions"
              :key="item"
              class="suggestion"
              :disabled="sending || voiceBusy"
              @click="send(item)"
            >
              <el-icon><ChatDotRound /></el-icon>
              <span>{{ item }}</span>
            </button>
          </div>
        </div>

        <template v-else>
          <div
            v-for="(message, index) in messages"
            :key="index"
            class="msg"
            :class="message.role"
          >
            <div v-if="message.role === 'assistant'" class="avatar assistant-avatar">
              <el-icon><MagicStick /></el-icon>
            </div>
            <div class="msg-body">
              <div v-if="message.stage" class="message-stage" :class="{ 'stage-error': message.error }" role="status">
                {{ message.stage }}
              </div>
              <div
                v-if="message.content"
                class="bubble"
                :class="{ 'bubble-markdown': message.role === 'assistant' }"
              >
                <MarkdownBody
                  v-if="message.role === 'assistant'"
                  :content="message.content"
                />
                <template v-else>{{ message.content }}</template>
              </div>
              <p v-if="message.error" class="message-stage stage-error">{{ message.error }}</p>

              <div
                v-if="message.role === 'assistant' && message.cards?.length"
                class="item-cards"
              >
                <article
                  v-for="card in message.cards"
                  :key="card.id"
                  class="item-card"
                >
                  <el-image
                    v-if="card.primary_photo"
                    class="card-photo"
                    :src="photoUrl(card.primary_photo)"
                    :preview-src-list="[photoUrl(card.primary_photo)]"
                    fit="cover"
                    preview-teleported
                  />
                  <div v-else class="card-photo card-photo--empty">
                    <el-icon :size="22"><Box /></el-icon>
                  </div>

                  <div class="card-main">
                    <div class="card-title-row">
                      <span class="card-name">{{ card.name }}</span>
                      <el-tag
                        v-if="card.status_label"
                        size="small"
                        :type="statusInfo(card.status).type"
                        effect="light"
                      >
                        {{ card.status_label }}
                      </el-tag>
                    </div>

                    <div class="card-location">
                      <el-icon><Location /></el-icon>
                      <span>{{ card.location_path || '未设置位置' }}</span>
                    </div>

                    <div class="card-meta">
                      <span v-if="card.category" class="card-category">
                        {{ card.category }}
                      </span>
                      <span class="card-qty">{{ card.quantity }} {{ card.unit }}</span>
                    </div>

                    <div v-if="card.tags?.length" class="card-tags">
                      <el-tag
                        v-for="tag in card.tags"
                        :key="tag"
                        size="small"
                        effect="plain"
                      >
                        {{ tag }}
                      </el-tag>
                    </div>

                    <p v-if="card.description" class="card-desc">
                      {{ card.description }}
                    </p>
                  </div>
                </article>
              </div>

              <div v-if="message.tool_calls?.length" class="trace">
                <el-collapse class="trace-collapse">
                  <el-collapse-item :name="`trace-${index}`">
                    <template #title>
                      <span class="trace-title">
                        <el-icon><Tools /></el-icon>
                        调用了 {{ message.tool_calls.length }} 个工具
                      </span>
                      <span class="trace-summary">
                        {{ traceSummary(message.tool_calls) }}
                      </span>
                    </template>
                    <div
                      v-for="(call, callIndex) in message.tool_calls"
                      :key="callIndex"
                      class="trace-call"
                    >
                      <div class="trace-call-head">
                        <span class="trace-name mono">{{ call.tool }}</span>
                        <el-tag
                          size="small"
                          effect="plain"
                          :type="toolOk(call) ? 'success' : 'danger'"
                        >
                          {{ toolOk(call) ? '成功' : '失败' }}
                        </el-tag>
                      </div>
                      <div class="trace-label">参数</div>
                      <pre class="trace-code">{{ prettyJson(call.args) }}</pre>
                      <div class="trace-label">结果</div>
                      <pre class="trace-code">{{ prettyJson(call.result) }}</pre>
                    </div>
                  </el-collapse-item>
                </el-collapse>
              </div>

              <div
                v-if="auth.isAdmin && message.role === 'assistant' && message.usage"
                class="msg-usage"
              >
                <span class="usage-total">
                  本轮 {{ formatTokens(message.usage.total_tokens) }} tokens
                </span>
                <span>输入 {{ formatTokens(message.usage.input_tokens) }}</span>
                <span>输出 {{ formatTokens(message.usage.output_tokens) }}</span>
                <span v-if="message.usage.llm_calls">
                  {{ message.usage.llm_calls }} 次模型调用
                </span>
              </div>
            </div>
            <div v-if="message.role === 'user'" class="avatar user-avatar">
              {{ userInitial }}
            </div>
          </div>

        </template>
      </div>

      <div class="composer">
        <el-input
          v-model="input"
          type="textarea"
          :autosize="{ minRows: 2, maxRows: 5 }"
          resize="none"
          maxlength="4000"
          placeholder="例如：把玄关的雨伞放到储物间/门后挂钩，并标记为常用"
          @keydown.enter.exact.prevent="send()"
        />
        <div class="composer-foot">
          <span class="composer-hint" role="status">
            {{ voicePhase === 'recording' ? '录音中，再点一下发送' : 'Enter 发送 · Shift + Enter 换行 · 删除类操作会先向你确认' }}
          </span>
          <div class="composer-actions">
            <el-button v-if="voicePhase === 'recording'" text @click="cancelRecording">取消录音</el-button>
            <el-button
              :icon="Microphone"
              :type="voicePhase === 'recording' ? 'danger' : 'default'"
              :disabled="sending || historyLoading || ['requesting', 'finishing'].includes(voicePhase) || status?.chat_configured === false"
              @click="toggleRecording"
            >
              {{ voicePhase === 'recording' ? '结束并发送' : '语音输入' }}
            </el-button>
            <el-button
              type="primary"
              :icon="Promotion"
              :loading="sending"
              :disabled="voiceBusy || !input.trim()"
              @click="send()"
            >
              发送
            </el-button>
          </div>
        </div>
      </div>
    </section>

    <el-drawer v-model="toolsVisible" title="AI 可调用的工具" size="440px">
      <p class="drawer-sub">
        AI 只能通过下列工具读写数据，与后台操作共用同一套服务层，行为保持一致。
      </p>
      <el-collapse>
        <el-collapse-item v-for="tool in tools" :key="tool.name" :name="tool.name">
          <template #title>
            <span class="mono tool-name">{{ tool.name }}</span>
          </template>
          <p class="tool-desc">{{ tool.description }}</p>
          <pre v-if="tool.parameters" class="trace-code">{{ prettyJson(tool.parameters) }}</pre>
        </el-collapse-item>
      </el-collapse>
    </el-drawer>

    <el-drawer v-model="sessionsVisible" title="会话记录" size="420px">
      <div class="session-actions">
        <el-button type="primary" :icon="Plus" @click="newSession">新建会话</el-button>
        <el-button :icon="Refresh" :loading="sessionsLoading" @click="loadSessions">刷新</el-button>
      </div>
      <p class="drawer-sub">
        每个会话独立保存消息与 token 统计；删除会话会同时删除其全部消息。
      </p>
      <div v-loading="sessionsLoading" class="session-list">
        <div
          v-for="item in sessions"
          :key="item.session_id"
          class="session-item"
          :class="{ active: item.session_id === sessionId }"
          @click="openSession(item)"
        >
          <div class="session-main">
            <div class="session-title">{{ item.title }}</div>
            <div class="session-meta">
              <span>{{ formatDate(item.updated_at) }}</span>
              <span>{{ item.message_count }} 条消息</span>
              <span v-if="auth.isAdmin">{{ formatTokens(item.usage?.total_tokens) }} tokens</span>
            </div>
            <div v-if="item.preview" class="session-preview">{{ item.preview }}</div>
          </div>
          <el-button
            text
            type="danger"
            :icon="Delete"
            title="删除会话"
            @click.stop="deleteSession(item)"
          />
        </div>
        <el-empty
          v-if="!sessions.length && !sessionsLoading"
          description="还没有会话，发送第一条消息即可创建"
          :image-size="70"
        />
      </div>
    </el-drawer>
  </div>
</template>

<style scoped>
.chat-page {
  height: 100%;
  min-height: 480px;
}

.chat-panel {
  flex: 1;
  min-height: 0;
  display: flex;
  flex-direction: column;
  padding: 0;
}

.chat-scroll {
  flex: 1;
  min-height: 0;
  overflow-y: auto;
  padding: 22px 22px 10px;
  scroll-behavior: smooth;
}

.chat-empty {
  height: 100%;
  display: flex;
  flex-direction: column;
  align-items: center;
  justify-content: center;
  text-align: center;
  padding: 20px 10px;
}

.orb {
  width: 58px;
  height: 58px;
  border-radius: 17px;
  display: grid;
  place-items: center;
  color: #fff;
  background: linear-gradient(135deg, #5fae9b, #2f7d6d);
  box-shadow: 0 12px 28px rgba(47, 125, 109, 0.28);
  margin-bottom: 18px;
}

.chat-empty h2 {
  margin: 0;
  font-size: 19px;
  font-weight: 650;
}

.chat-empty p {
  margin: 8px 0 22px;
  color: var(--muted);
  font-size: 13px;
}

.suggestions {
  display: flex;
  flex-wrap: wrap;
  justify-content: center;
  gap: 9px;
  max-width: 660px;
}

.suggestion {
  display: inline-flex;
  align-items: center;
  gap: 7px;
  border: 1px solid var(--line);
  background: #fbfdfc;
  color: var(--ink-2);
  border-radius: 999px;
  padding: 8px 14px;
  font-size: 12.5px;
  font-family: inherit;
  cursor: pointer;
  transition: all 0.15s;
}

.suggestion:hover:not(:disabled) {
  border-color: var(--brand-line);
  background: var(--brand-soft);
  color: var(--brand-deep);
}

.suggestion:disabled {
  opacity: 0.6;
  cursor: not-allowed;
}

.suggestion .el-icon {
  color: var(--brand);
}

.msg {
  display: flex;
  gap: 10px;
  margin-bottom: 20px;
  align-items: flex-start;
}

.msg.user {
  justify-content: flex-end;
}

.msg-body {
  max-width: min(78%, 760px);
  min-width: 0;
}

.msg.user .msg-body {
  display: flex;
  flex-direction: column;
  align-items: flex-end;
}

.message-stage {
  margin: 3px 0 5px;
  color: var(--muted);
  font-size: 12px;
  line-height: 1.5;
}

.message-stage.stage-error {
  color: var(--el-color-danger);
}

.avatar {
  width: 30px;
  height: 30px;
  border-radius: 9px;
  flex: none;
  display: grid;
  place-items: center;
  font-size: 13px;
  font-weight: 600;
}

.assistant-avatar {
  background: linear-gradient(135deg, #5fae9b, #2f7d6d);
  color: #fff;
}

.user-avatar {
  background: #e8f2ef;
  color: var(--brand-deep);
}

.bubble {
  padding: 11px 14px;
  border-radius: 13px;
  font-size: 13.5px;
  line-height: 1.75;
  white-space: pre-wrap;
  word-break: break-word;
}

.assistant .bubble {
  background: #f5f9f7;
  border: 1px solid var(--line);
  border-top-left-radius: 4px;
  color: var(--ink);
}

.user .bubble {
  background: var(--brand);
  color: #fff;
  border-top-right-radius: 4px;
}

.bubble-markdown {
  white-space: normal;
}

.item-cards {
  display: grid;
  grid-template-columns: repeat(auto-fill, minmax(280px, 1fr));
  gap: 10px;
  margin-top: 10px;
}

.item-card {
  display: flex;
  gap: 11px;
  padding: 10px;
  border: 1px solid var(--line);
  border-radius: 12px;
  background: #fff;
  box-shadow: 0 1px 2px rgba(28, 58, 50, 0.04);
}

.card-photo {
  width: 76px;
  height: 76px;
  flex: none;
  border-radius: 9px;
  overflow: hidden;
  background: #eef4f1;
  cursor: zoom-in;
}

.card-photo :deep(img) {
  width: 100%;
  height: 100%;
  object-fit: cover;
  display: block;
}

.card-photo--empty {
  display: grid;
  place-items: center;
  color: #9db3ac;
  cursor: default;
}

.card-main {
  flex: 1;
  min-width: 0;
}

.card-title-row {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 8px;
}

.card-name {
  font-size: 13.5px;
  font-weight: 650;
  color: var(--ink);
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
}

.card-location {
  display: flex;
  align-items: center;
  gap: 4px;
  margin-top: 4px;
  font-size: 11.5px;
  color: var(--muted);
}

.card-location .el-icon {
  flex: none;
}

.card-location span {
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
}

.card-meta {
  display: flex;
  align-items: center;
  gap: 8px;
  margin-top: 5px;
  font-size: 11.5px;
  color: var(--ink-2);
}

.card-category {
  padding: 1px 7px;
  border-radius: 999px;
  background: var(--brand-soft);
  color: var(--brand-deep);
}

.card-qty {
  color: var(--muted);
}

.card-tags {
  display: flex;
  flex-wrap: wrap;
  gap: 4px;
  margin-top: 6px;
}

.card-desc {
  display: -webkit-box;
  margin: 6px 0 0;
  overflow: hidden;
  color: var(--muted);
  font-size: 11.5px;
  line-height: 1.6;
  -webkit-box-orient: vertical;
  -webkit-line-clamp: 2;
}

.trace {
  margin-top: 8px;
  border: 1px solid var(--line);
  border-radius: 11px;
  background: #fcfdfd;
  padding: 0 12px;
  max-width: 100%;
}

.trace-collapse {
  border: none;
}

.trace-collapse :deep(.el-collapse-item__header) {
  height: 36px;
  border-bottom: none;
  font-size: 11.5px;
  color: var(--muted);
  background: transparent;
  gap: 7px;
}

.trace-collapse :deep(.el-collapse-item__arrow) {
  margin-left: 4px;
}

.trace-collapse :deep(.el-collapse-item__wrap) {
  border-bottom: none;
  background: transparent;
}

.trace-collapse :deep(.el-collapse-item__content) {
  padding: 2px 0 10px;
}

.trace-title {
  display: inline-flex;
  align-items: center;
  gap: 6px;
}

.trace-summary {
  margin-left: auto;
  margin-right: 8px;
  font-size: 10.5px;
  color: var(--muted);
}

.trace-call + .trace-call {
  margin-top: 10px;
  padding-top: 10px;
  border-top: 1px dashed var(--line);
}

.trace-call-head {
  display: flex;
  align-items: center;
  gap: 8px;
  margin-bottom: 2px;
}

.trace-name {
  color: var(--brand-deep);
  font-weight: 600;
  font-size: 12px;
}

.msg-usage {
  display: flex;
  flex-wrap: wrap;
  gap: 10px;
  margin-top: 6px;
  font-size: 10.5px;
  color: var(--muted);
}

.msg-usage .usage-total {
  color: var(--brand-deep);
  font-weight: 600;
}

.trace-label {
  font-size: 10.5px;
  color: var(--muted);
  margin: 6px 0 3px;
  letter-spacing: 0.04em;
}

.trace-code {
  margin: 0;
  padding: 8px 10px;
  border-radius: 8px;
  background: #f2f6f4;
  color: #344a44;
  font-family: 'JetBrains Mono', 'Cascadia Code', Consolas, monospace;
  font-size: 11px;
  line-height: 1.55;
  max-height: 190px;
  overflow: auto;
  white-space: pre-wrap;
  word-break: break-word;
}

.composer {
  flex: none;
  border-top: 1px solid var(--line);
  padding: 12px 16px 14px;
  background: #fff;
  border-radius: 0 0 16px 16px;
}

.composer :deep(.el-textarea__inner) {
  box-shadow: none;
  border: 1px solid var(--line);
  padding: 10px 12px;
  font-size: 13.5px;
  line-height: 1.7;
  background: #fbfdfc;
}

.composer :deep(.el-textarea__inner:focus) {
  border-color: var(--brand-line);
  background: #fff;
}

.composer-foot {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 12px;
  margin-top: 10px;
}

.composer-hint {
  font-size: 11px;
  color: var(--muted);
}

.composer-actions {
  display: flex;
  flex: none;
  align-items: center;
}

.drawer-sub {
  margin: 0 0 14px;
  color: var(--muted);
  font-size: 12.5px;
  line-height: 1.7;
}

.tool-name {
  color: var(--brand-deep);
  font-weight: 600;
  font-size: 12.5px;
}

.tool-desc {
  margin: 0 0 8px;
  font-size: 12.5px;
  line-height: 1.7;
  color: var(--ink-2);
}

.session-actions {
  display: flex;
  gap: 8px;
  margin-bottom: 12px;
}

.session-list {
  display: flex;
  flex-direction: column;
  gap: 8px;
  min-height: 140px;
}

.session-item {
  display: flex;
  gap: 8px;
  padding: 10px 12px;
  border: 1px solid var(--line);
  border-radius: 11px;
  cursor: pointer;
  transition: border-color 0.15s, background 0.15s;
}

.session-item:hover {
  border-color: var(--brand-line);
  background: var(--brand-soft);
}

.session-item.active {
  border-color: var(--brand);
  background: var(--brand-soft);
}

.session-main {
  flex: 1;
  min-width: 0;
}

.session-title {
  font-size: 13px;
  font-weight: 600;
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
}

.session-meta {
  display: flex;
  flex-wrap: wrap;
  gap: 8px;
  margin-top: 4px;
  font-size: 10.5px;
  color: var(--muted);
}

.session-preview {
  margin-top: 5px;
  font-size: 11px;
  color: var(--muted);
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
}

.session-item :deep(.el-button) {
  flex: none;
  align-self: center;
}
</style>
