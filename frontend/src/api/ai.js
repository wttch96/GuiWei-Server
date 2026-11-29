import request, { clearExpiredSession } from './request'

export const streamChat = (data, onEvent, signal) => readChat('/ai/chat/stream', JSON.stringify(data), onEvent, signal)

export function streamVoiceChat(audio, filename, sessionId, onEvent, signal) {
  const form = new FormData()
  form.append('file', audio, filename)
  form.append('session_id', sessionId)
  return readChat('/ai/chat/voice/stream', form, onEvent, signal)
}

async function readChat(path, body, onEvent, signal) {
  const token = localStorage.getItem('guiwei_token')
  const headers = { Accept: 'application/x-ndjson' }
  if (token) headers.Authorization = `Bearer ${token}`
  if (typeof body === 'string') headers['Content-Type'] = 'application/json'
  const endpoint = `${request.defaults.baseURL.replace(/\/$/, '')}${path}`
  const response = await fetch(endpoint, { method: 'POST', headers, body, signal, redirect: 'error' })
  if (!response.ok) {
    if (response.status === 401 && localStorage.getItem('guiwei_token') === token) clearExpiredSession()
    const failure = await response.json().catch(() => null)
    throw new Error(failure?.message || `请求失败（HTTP ${response.status}）`)
  }
  if (!response.body || !response.headers.get('Content-Type')?.includes('application/x-ndjson')) {
    throw new Error('服务器没有返回对话流')
  }
  const reader = response.body.getReader()
  const decoder = new TextDecoder()
  let pending = ''
  try {
    while (true) {
      const { value, done } = await reader.read()
      pending += decoder.decode(value, { stream: !done })
      const lines = pending.split('\n')
      pending = lines.pop()
      for (const line of lines) if (line.trim()) onEvent(JSON.parse(line))
      if (done) {
        if (pending.trim()) onEvent(JSON.parse(pending))
        return
      }
    }
  } finally {
    await reader.cancel().catch(() => {})
    reader.releaseLock()
  }
}
// 对话 / 视觉识图 / 多物品检测的能力状态
export const getAiStatus = () => request.get('/ai/status')
// DeepSeek 账户余额；refresh=true 时跳过后端 60 秒缓存
export const getAiBalance = (refresh = false) =>
  request.get('/ai/balance', { params: refresh ? { refresh: 1 } : {} })
export const getSessionMessages = (sessionId) =>
  request.get(`/ai/sessions/${sessionId}/messages`)
export const getSessions = () => request.get('/ai/sessions')
export const removeSession = (sessionId) =>
  request.delete(`/ai/sessions/${sessionId}`)
export const getPrompts = () => request.get('/ai/prompts')
export const updatePrompt = (key, content) =>
  request.put(`/ai/prompts/${key}`, { content })
export const resetPrompt = (key) => request.post(`/ai/prompts/${key}/reset`)
export const getTools = () => request.get('/ai/tools')
