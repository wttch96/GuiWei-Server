<script setup>
import { computed, onMounted, reactive, ref } from 'vue'
import { RouterLink } from 'vue-router'
import { ElMessage } from 'element-plus'
import { Plus, Refresh } from '@element-plus/icons-vue'
import { createMember, listUsers, setUserStatus, updateUser } from '../api/auth'
import { useAuthStore } from '../stores/auth'
import { formatDate } from '../utils/format'

const store = useAuthStore()
const users = ref([])
const loading = ref(false)
const saving = ref(false)
const editing = ref(false)
const selectedId = ref(null)
const form = reactive({ username: '', nickname: '', household_role: '', password: '' })
const disabling = ref(null)
const disabledUntil = ref(null)
const canSave = computed(() => form.username.trim() && (selectedId.value || form.password.length >= 15))

async function load() {
  loading.value = true
  try {
    users.value = await listUsers()
  } finally {
    loading.value = false
  }
}

function edit(user) {
  selectedId.value = user?.id ?? null
  Object.assign(form, {
    username: user?.username ?? '',
    nickname: user?.nickname ?? '',
    household_role: user?.household_role ?? '',
    password: '',
  })
  editing.value = true
}

function replaceRow(user) {
  users.value = users.value.some((row) => row.id === user.id)
    ? users.value.map((row) => row.id === user.id ? user : row)
    : [...users.value, user]
}

async function save() {
  if (!canSave.value || saving.value) return
  saving.value = true
  const profile = {
    username: form.username.trim(),
    nickname: form.nickname.trim(),
    household_role: form.household_role || '',
  }
  try {
    const user = selectedId.value
      ? await updateUser(selectedId.value, profile)
      : await createMember({ ...profile, password: form.password })
    replaceRow(user)
    editing.value = false
    ElMessage.success(selectedId.value ? '资料已保存' : '成员账号已创建')
    if (user.id === store.admin?.id) await store.fetchMe()
  } finally {
    saving.value = false
  }
}

function openDisable(user) {
  disabledUntil.value = new Date(Date.now() + 3600_000)
  disabling.value = user
}

async function changeStatus(user, until) {
  if (saving.value) return
  if (until && until <= new Date()) {
    ElMessage.warning('请选择晚于当前时间的截止时间')
    return
  }
  saving.value = true
  try {
    replaceRow(await setUserStatus(user.id, until?.toISOString() ?? null))
    disabling.value = null
    ElMessage.success(until ? '账号已停用' : '账号已恢复')
  } finally {
    saving.value = false
  }
}

onMounted(load)
</script>

<template>
  <div class="page">
    <div class="page-head">
      <div>
        <h1 class="page-title">用户管理</h1>
        <p class="page-sub">管理家庭账号和 AI 对话使用的个人资料</p>
      </div>
      <div>
        <el-button :icon="Refresh" :loading="loading" @click="load">刷新</el-button>
        <el-button type="primary" :icon="Plus" @click="edit()">添加成员</el-button>
      </div>
    </div>

    <section class="panel panel--flush">
      <el-table v-loading="loading" :data="users" row-key="id">
        <el-table-column prop="username" label="用户名" min-width="120" show-overflow-tooltip />
        <el-table-column label="昵称" min-width="110" show-overflow-tooltip>
          <template #default="{ row }">{{ row.nickname || '—' }}</template>
        </el-table-column>
        <el-table-column label="家庭身份" width="108">
          <template #default="{ row }">{{ row.household_role || '未设置' }}</template>
        </el-table-column>
        <el-table-column label="权限" width="92">
          <template #default="{ row }">{{ row.role === 'admin' ? '管理员' : '成员' }}</template>
        </el-table-column>
        <el-table-column label="状态" min-width="155">
          <template #default="{ row }">
            <el-tag :type="row.disabled ? 'warning' : 'success'" size="small" effect="plain">
              {{ row.disabled ? '暂时停用' : '可登录' }}
            </el-tag>
            <div v-if="row.disabled" class="muted until">至 {{ formatDate(row.disabled_until) }}</div>
          </template>
        </el-table-column>
        <el-table-column label="最近登录" min-width="145">
          <template #default="{ row }">{{ formatDate(row.last_login_at) }}</template>
        </el-table-column>
        <el-table-column label="操作" min-width="200">
          <template #default="{ row }">
            <el-button link type="primary" @click="edit(row)">编辑</el-button>
            <RouterLink class="el-button el-button--primary is-link"
              :to="{ name: 'logs', query: { actor_id: row.id } }">日志</RouterLink>
            <template v-if="row.role === 'member'">
              <el-button v-if="row.disabled" link type="success" :disabled="saving"
                @click="changeStatus(row, null)">立即恢复</el-button>
              <el-button v-else link type="warning" :disabled="saving" @click="openDisable(row)">临时停用</el-button>
            </template>
          </template>
        </el-table-column>
      </el-table>
    </section>

    <el-dialog v-model="editing" :title="selectedId ? '编辑用户资料' : '添加家庭成员'" width="440px"
      append-to-body @closed="form.password = ''">
      <el-form label-position="top" @submit.prevent="save">
        <el-form-item label="用户名" required>
          <el-input v-model="form.username" maxlength="64" autocomplete="off" />
        </el-form-item>
        <el-form-item label="昵称">
          <el-input v-model="form.nickname" maxlength="64" />
        </el-form-item>
        <el-form-item label="家庭身份">
          <el-select v-model="form.household_role" placeholder="未设置" clearable>
            <el-option v-for="role in ['男主人', '女主人', '家庭成员']" :key="role" :label="role" :value="role" />
          </el-select>
        </el-form-item>
        <el-form-item v-if="!selectedId" label="初始密码（至少 15 个字符）" required>
          <el-input v-model="form.password" maxlength="128" type="password" autocomplete="new-password" show-password />
        </el-form-item>
      </el-form>
      <template #footer>
        <el-button @click="editing = false">取消</el-button>
        <el-button type="primary" :disabled="!canSave" :loading="saving" @click="save">保存</el-button>
      </template>
    </el-dialog>

    <el-dialog :model-value="!!disabling" title="临时停用账号" width="440px" append-to-body
      @update:model-value="!$event && (disabling = null)">
      <el-form label-position="top">
        <p class="disable-detail">{{ disabling?.username }} 的会话将失效。到期后可重新登录。</p>
        <el-form-item label="停用至（本机时间）" required>
          <el-date-picker v-model="disabledUntil" type="datetime" placeholder="选择日期和时间" />
        </el-form-item>
      </el-form>
      <template #footer>
        <el-button @click="disabling = null">取消</el-button>
        <el-button type="warning" :loading="saving" :disabled="!disabledUntil"
          @click="changeStatus(disabling, disabledUntil)">确认停用</el-button>
      </template>
    </el-dialog>
  </div>
</template>

<style scoped>
.until {
  margin-top: 3px;
  font-size: 12px;
}

.disable-detail {
  margin: 0 0 16px;
}
</style>
