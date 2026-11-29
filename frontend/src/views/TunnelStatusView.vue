<script setup>
import { onMounted, ref } from 'vue'
import { Refresh } from '@element-plus/icons-vue'
import request from '../api/request'
import { formatDate } from '../utils/format'

const info = ref(null)
const loading = ref(false)
const failed = ref(false)

async function refresh() {
  loading.value = true
  failed.value = false
  try {
    info.value = await request.get('/tunnel/status')
  } catch {
    failed.value = true
  } finally {
    loading.value = false
  }
}

onMounted(refresh)
</script>

<template>
  <div class="page">
    <div class="page-head">
      <h1 class="page-title">内网穿透</h1>
      <el-button :icon="Refresh" :loading="loading" @click="refresh">刷新状态</el-button>
    </div>

    <section class="panel tunnel-panel" v-loading="loading">
      <el-alert v-if="failed" type="error" title="读取检测结果失败" :closable="false" />
      <el-empty
        v-else-if="info?.status === 'unconfigured' || info?.status === 'invalid'"
        :description="info.status === 'unconfigured' ? '尚未配置公网 HTTPS 地址' : '公网 HTTPS 地址格式无效'"
      />
      <el-descriptions v-else-if="info" :column="1" border>
        <el-descriptions-item label="连接状态">
          <el-tag :type="info.status === 'online' ? 'success' : 'danger'">
            {{ info.status === 'online' ? '公网可达' : '公网检测未通过' }}
          </el-tag>
        </el-descriptions-item>
        <el-descriptions-item label="公网 HTTPS">
          <el-link :href="info.public_url + '/api/health'" target="_blank" rel="noopener noreferrer">
            {{ info.public_url }}
          </el-link>
        </el-descriptions-item>
        <el-descriptions-item label="HTTP 状态">{{ info.http_status ?? '未收到响应' }}</el-descriptions-item>
        <el-descriptions-item label="检测耗时">{{ info.latency_ms }} ms</el-descriptions-item>
        <el-descriptions-item label="最近检测">{{ formatDate(info.checked_at, 'YYYY-MM-DD HH:mm:ss') }}</el-descriptions-item>
      </el-descriptions>
    </section>
  </div>
</template>

<style scoped>
.tunnel-panel {
  min-height: 150px;
  padding: 18px;
}
</style>
