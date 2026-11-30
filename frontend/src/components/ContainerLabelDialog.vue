<script setup>
import { ref, watch } from 'vue'
import { ElMessage, ElMessageBox } from 'element-plus'
import { createContainerLabel, deleteContainerLabel, getContainerLabel } from '../api/containers'

const props = defineProps({ container: Object })
const emit = defineEmits(['close'])
const info = ref(null)
const busy = ref(false)
const urlInput = ref(null)

async function run(action) {
  if (!props.container || busy.value) return
  busy.value = true
  try { await action(props.container.id) } catch { /* Axios displays the API error. */ }
  finally { busy.value = false }
}

function refresh() {
  info.value = null
  return run(async (id) => { info.value = await getContainerLabel(id) })
}

function generate() {
  return run(async (id) => { info.value = await createContainerLabel(id) })
}

async function revoke() {
  try {
    await ElMessageBox.confirm('原二维码和 NFC 标签将立即失效。重新生成后，要重新打印和写入。', '停用容器标签', { type: 'warning' })
  } catch { return }
  await run(async (id) => {
    await deleteContainerLabel(id)
    info.value = { configured: true, url: null, qr: null }
  })
}

async function copy() {
  try {
    await navigator.clipboard.writeText(info.value.url)
    ElMessage.success('已复制链接')
  } catch {
    urlInput.value?.select()
    ElMessage.info('链接已选中，请手动复制')
  }
}

watch(() => props.container, (container) => { if (container) refresh() })
</script>

<template>
  <el-dialog
    :model-value="Boolean(container)"
    :title="`二维码 / NFC：${container?.display_name || ''}`"
    width="440px"
    :before-close="(done) => { if (!busy) done() }"
    @update:model-value="(value) => { if (!value) emit('close') }"
  >
    <div v-loading="busy" class="label-panel">
      <template v-if="info?.url">
        <img :src="info.qr" width="220" height="220" alt="容器二维码">
        <el-input ref="urlInput" aria-label="容器标签链接" :model-value="info.url" readonly />
        <p>打印二维码贴在容器上，或用 iPhone 的 NFC Tools 把这条链接写入标签。扫码和碰一碰都打开同一份清单，登录后才可查看。</p>
        <div class="label-actions">
          <el-button @click="copy">复制链接</el-button>
          <el-button tag="a" :href="info.qr" :download="`guiwei-container-${container.id}.png`">下载二维码</el-button>
          <el-button type="danger" text @click="revoke">停用</el-button>
        </div>
      </template>
      <template v-else-if="info?.configured">
        <p>为这个容器生成固定链接。容器改名或挪位置、清单更新，都不需要重贴标签。</p>
        <el-button type="primary" :disabled="busy" @click="generate">生成标签</el-button>
      </template>
      <el-alert v-else-if="info" title="容器标签尚未启用" description="请在后端配置 CONTAINER_LABEL_ORIGIN，并确认 iPhone 在家里能访问该地址。" type="info" :closable="false" />
      <el-button v-else-if="!busy" @click="refresh">重试</el-button>
    </div>
  </el-dialog>
</template>

<style scoped>
.label-panel { display: grid; justify-items: center; gap: 12px; min-height: 56px; }
.label-panel p { color: var(--muted); line-height: 1.6; margin: 0; }
.label-actions { display: flex; flex-wrap: wrap; gap: 8px; }
.label-actions .el-button { margin: 0; }
</style>
