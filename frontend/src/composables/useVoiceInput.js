import { onBeforeUnmount, ref } from 'vue'
import { ElMessage } from 'element-plus'

const audioFormats = {
  'audio/webm;codecs=opus': 'webm',
  'audio/mp4': 'm4a',
  'audio/ogg;codecs=opus': 'ogg',
}

export function useVoiceInput(submit) {
  const voicePhase = ref('idle')
  let active = null

  function stopTracks(stream) {
    stream?.getTracks().forEach((track) => track.stop())
  }

  function releaseCapture() {
    const capture = active
    active = null
    voicePhase.value = 'idle'
    if (!capture) return
    clearTimeout(capture.timer)
    if (capture.recorder?.state === 'recording') capture.recorder.stop()
    stopTracks(capture.stream)
  }

  function cancelRecording() {
    if (voicePhase.value !== 'sending') releaseCapture()
  }

  function finishRecording() {
    if (voicePhase.value !== 'recording') return
    clearTimeout(active.timer)
    voicePhase.value = 'sending'
    if (active.recorder.state === 'recording') active.recorder.stop()
  }

  async function startRecording(maxSeconds = 60) {
    if (active) return
    if (!window.isSecureContext) {
      ElMessage.warning('请在 Mac mini 上用 localhost 打开后台，或通过 HTTPS 使用麦克风')
      return
    }
    const mimeType = Object.keys(audioFormats).find((type) => window.MediaRecorder?.isTypeSupported(type))
    if (!navigator.mediaDevices?.getUserMedia || !mimeType) {
      ElMessage.warning('当前浏览器不支持录音，请使用 Safari 或 Chrome')
      return
    }

    const capture = {}
    active = capture
    voicePhase.value = 'requesting'
    try {
      const stream = await navigator.mediaDevices.getUserMedia({ audio: true })
      if (active !== capture) {
        stopTracks(stream)
        return
      }
      capture.stream = stream
      const recorder = new MediaRecorder(stream, { mimeType, audioBitsPerSecond: 32000 })
      capture.recorder = recorder
      const chunks = []
      recorder.ondataavailable = ({ data }) => {
        if (data.size) chunks.push(data)
      }
      recorder.onerror = () => {
        if (active !== capture) return
        releaseCapture()
        ElMessage.error('录音已中断，请重新录制')
      }
      recorder.onstop = async () => {
        if (active !== capture) return
        if (voicePhase.value !== 'sending') {
          releaseCapture()
          ElMessage.error('录音已中断，请重新录制')
          return
        }
        stopTracks(stream)
        try {
          if (!chunks.length) {
            ElMessage.warning('录音为空，请重新录制')
            return
          }
          const audio = new Blob(chunks, { type: mimeType.split(';')[0] })
          await submit(audio, `voice.${audioFormats[mimeType]}`)
        } catch {
          // 请求层显示服务端错误。
        } finally {
          if (active === capture) releaseCapture()
        }
      }
      recorder.start()
      voicePhase.value = 'recording'
      capture.timer = setTimeout(finishRecording, maxSeconds * 1000)
    } catch (error) {
      if (active !== capture) return
      releaseCapture()
      ElMessage.error(error.name === 'NotAllowedError'
        ? '请在浏览器中允许麦克风访问'
        : '无法开始录音，请检查麦克风后重试')
    }
  }

  onBeforeUnmount(cancelRecording)
  return { voicePhase, startRecording, finishRecording, cancelRecording }
}
