<script setup>
import { computed, onBeforeUnmount, onMounted, reactive, ref, watch } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { ElMessage } from 'element-plus'
import { ArrowDown, Expand, Fold, MagicStick } from '@element-plus/icons-vue'
import { useAuthStore } from '../stores/auth'
import { changePassword, createMember } from '../api/auth'
import { getAiBalance } from '../api/ai'
import SideNav from '../components/SideNav.vue'

const route = useRoute()
const router = useRouter()
const store = useAuthStore()

const collapsed = ref(false)
const mainRef = ref()
const memberVisible = ref(false)
const memberSaving = ref(false)
const memberForm = reactive({ username: '', password: '' })
const pwdVisible = ref(false)
const pwdSaving = ref(false)
const pwdRef = ref()
const pwdForm = reactive({ old_password: '', new_password: '', confirm: '' })

const pageTitle = computed(() => route.meta.title || '管理后台')
const initial = computed(() => (store.adminName || '管').slice(0, 1))

// ===== 顶栏 DeepSeek 余额 =====
// 后端缓存 60 秒；页面每 5 分钟刷新一次，点击胶囊可强制刷新。
const balance = ref(null)
const balanceLoading = ref(false)
let balanceTimer = null

const balanceSymbol = computed(() => (balance.value?.currency === 'USD' ? '$' : '¥'))
const balanceValue = computed(() => {
  const total = balance.value?.total
  if (total === null || total === undefined || total === '') return '—'
  return `${balanceSymbol.value}${total}`
})
// 余额低于 5 元时用橙色提醒
const balanceLow = computed(() => {
  const total = Number(balance.value?.total)
  return Number.isFinite(total) && total < 5
})
const balanceTip = computed(() => {
  const info = balance.value
  if (!info) return 'DeepSeek 余额'
  if (info.error) return `${info.error}（点击重试）`
  const parts = [`可用余额 ${balanceValue.value}`]
  if (info.granted) parts.push(`赠送 ${balanceSymbol.value}${info.granted}`)
  if (info.topped_up) parts.push(`充值 ${balanceSymbol.value}${info.topped_up}`)
  return `${parts.join(' · ')}（点击刷新）`
})

/** 拉取余额；refresh=true 时跳过后端缓存。 */
async function loadBalance(refresh = false) {
  if (!store.isAdmin) return
  balanceLoading.value = true
  try {
    balance.value = await getAiBalance(refresh)
  } catch {
    // 请求层已提示错误，头部保持原样
  } finally {
    balanceLoading.value = false
  }
}

const validateConfirm = (_rule, value, callback) => {
  if (!value) return callback(new Error('请再次输入新密码'))
  if (value !== pwdForm.new_password) return callback(new Error('两次输入的密码不一致'))
  callback()
}

const pwdRules = {
  old_password: [{ required: true, message: '请输入原密码', trigger: 'blur' }],
  new_password: [
    { required: true, message: '请输入新密码', trigger: 'blur' },
    { min: 15, max: 128, message: '密码须为 15 至 128 个字符', trigger: 'blur' },
  ],
  confirm: [{ validator: validateConfirm, trigger: 'blur' }],
}

function openPassword() {
  Object.assign(pwdForm, { old_password: '', new_password: '', confirm: '' })
  pwdVisible.value = true
}

async function submitPassword() {
  await pwdRef.value.validate()
  pwdSaving.value = true
  try {
    await changePassword({
      old_password: pwdForm.old_password,
      new_password: pwdForm.new_password,
    })
    ElMessage.success('密码已更新')
    pwdVisible.value = false
  } finally {
    pwdSaving.value = false
  }
}

async function submitMember() {
  if (!memberForm.username.trim() || memberForm.password.length < 15) return
  memberSaving.value = true
  try {
    await createMember({ username: memberForm.username.trim(), password: memberForm.password })
    ElMessage.success('成员账号已创建，可以在归位登录')
    memberVisible.value = false
  } finally {
    memberSaving.value = false
  }
}

function onCommand(command) {
  if (command === 'member') {
    Object.assign(memberForm, { username: '', password: '' })
    memberVisible.value = true
  }
  if (command === 'password') openPassword()
  if (command === 'logout') {
    store.logout()
    router.replace('/login')
  }
}

onMounted(() => {
  if (!store.admin) store.fetchMe().catch(() => {})
  loadBalance()
  balanceTimer = window.setInterval(() => loadBalance(), 5 * 60 * 1000)
})

onBeforeUnmount(() => {
  if (balanceTimer) window.clearInterval(balanceTimer)
})

watch(
  () => route.path,
  () => {
    mainRef.value?.$el.scrollTo({ top: 0 })
  },
)
</script>

<template>
  <el-container class="admin-shell">
    <el-aside :width="collapsed ? '68px' : '224px'" class="aside">
      <SideNav :collapsed="collapsed" />
    </el-aside>

    <el-container class="body">
      <el-header class="topbar" height="60px">
        <div class="topbar-left">
          <el-button
            text
            class="nav-toggle"
            :title="collapsed ? '展开侧栏' : '收起侧栏'"
            :aria-label="collapsed ? '展开侧栏' : '收起侧栏'"
            :aria-expanded="!collapsed"
            @click="collapsed = !collapsed"
          >
            <el-icon :size="18">
              <Expand v-if="collapsed" />
              <Fold v-else />
            </el-icon>
          </el-button>
          <el-breadcrumb separator="/">
            <el-breadcrumb-item :to="{ name: 'dashboard' }">工作台</el-breadcrumb-item>
            <el-breadcrumb-item v-if="route.name === 'room-detail'" :to="{ name: 'rooms' }">
              房间与容器
            </el-breadcrumb-item>
            <el-breadcrumb-item>{{ pageTitle }}</el-breadcrumb-item>
          </el-breadcrumb>
        </div>
        <div class="topbar-right">
          <el-tooltip
            v-if="balance?.configured"
            :content="balanceTip"
            placement="bottom"
            :show-after="300"
          >
            <button
              type="button"
              class="balance-chip"
              :class="{ low: balanceLow, error: !!balance?.error }"
              :disabled="balanceLoading"
              @click="loadBalance(true)"
            >
              <span class="balance-dot" />
              <span class="balance-brand">DeepSeek</span>
              <span class="balance-amount">{{ balanceLoading ? '…' : balanceValue }}</span>
            </button>
          </el-tooltip>
          <el-button class="ai-btn" :icon="MagicStick" @click="router.push('/ai')">AI 助手</el-button>
          <el-dropdown trigger="click" @command="onCommand">
            <button type="button" class="user-chip" aria-label="账户">
              <el-avatar :size="30" class="avatar">{{ initial }}</el-avatar>
              <span class="user-name">{{ store.adminName }}</span>
              <el-icon class="muted"><ArrowDown /></el-icon>
            </button>
            <template #dropdown>
              <el-dropdown-menu>
                <el-dropdown-item v-if="store.isAdmin" command="member">添加家庭成员</el-dropdown-item>
                <el-dropdown-item command="password">修改密码</el-dropdown-item>
                <el-dropdown-item command="logout" divided>退出登录</el-dropdown-item>
              </el-dropdown-menu>
            </template>
          </el-dropdown>
        </div>
      </el-header>

      <el-main ref="mainRef" class="main">
        <router-view />
      </el-main>
    </el-container>

    <el-dialog v-model="memberVisible" title="添加家庭成员" width="420px" append-to-body
      @closed="memberForm.password = ''">
      <el-form label-position="top" @submit.prevent="submitMember">
        <el-form-item label="成员账号">
          <el-input v-model="memberForm.username" maxlength="64" autocomplete="off" />
        </el-form-item>
        <el-form-item label="初始密码（至少 15 个字符）">
          <el-input v-model="memberForm.password" type="password" maxlength="128" autocomplete="new-password" show-password />
        </el-form-item>
      </el-form>
      <template #footer>
        <el-button @click="memberVisible = false">取消</el-button>
        <el-button type="primary" :loading="memberSaving"
          :disabled="!memberForm.username.trim() || memberForm.password.length < 15"
          @click="submitMember">创建成员</el-button>
      </template>
    </el-dialog>

    <el-dialog v-model="pwdVisible" title="修改密码" width="420px" append-to-body>
      <el-form ref="pwdRef" :model="pwdForm" :rules="pwdRules" label-position="top">
        <el-form-item label="原密码" prop="old_password">
          <el-input v-model="pwdForm.old_password" type="password" show-password />
        </el-form-item>
        <el-form-item label="新密码" prop="new_password">
          <el-input v-model="pwdForm.new_password" type="password" show-password />
        </el-form-item>
        <el-form-item label="确认新密码" prop="confirm">
          <el-input v-model="pwdForm.confirm" type="password" show-password />
        </el-form-item>
      </el-form>
      <template #footer>
        <el-button @click="pwdVisible = false">取消</el-button>
        <el-button type="primary" :loading="pwdSaving" @click="submitPassword">
          保存
        </el-button>
      </template>
    </el-dialog>
  </el-container>
</template>

<style scoped>
.admin-shell {
  height: 100vh;
  height: 100dvh;
  overflow: hidden;
}

.aside {
  background: var(--sidebar);
  transition: width 0.2s ease;
  overflow: hidden;
}

.body {
  min-width: 0;
}

.topbar {
  background: #fff;
  border-bottom: 1px solid var(--line);
  display: flex;
  align-items: center;
  justify-content: space-between;
  padding: 0 26px 0 20px;
  flex: none;
}

.topbar-left {
  display: flex;
  align-items: center;
  gap: 12px;
}

.nav-toggle {
  width: 34px;
  padding: 0;
  color: var(--muted);
}

.topbar-left :deep(.el-breadcrumb__inner) {
  font-weight: 500;
  font-size: 13px;
}

.topbar-right {
  display: flex;
  align-items: center;
  gap: 14px;
}

.ai-btn {
  color: var(--brand);
  border-color: var(--brand-line);
  background: var(--brand-soft);
}

.balance-chip {
  display: inline-flex;
  align-items: center;
  gap: 6px;
  height: 32px;
  padding: 0 11px;
  border: 1px solid var(--line);
  border-radius: 999px;
  background: #fff;
  font-family: inherit;
  font-size: 12px;
  color: var(--ink-2);
  cursor: pointer;
  transition: border-color 0.15s, background 0.15s;
}

.balance-chip:hover {
  border-color: var(--brand-line);
  background: #f7fbf9;
}

.balance-chip:disabled {
  cursor: default;
  opacity: 0.75;
}

.balance-dot {
  width: 7px;
  height: 7px;
  border-radius: 50%;
  background: #3fae87;
  flex: none;
}

.balance-brand {
  color: var(--muted);
}

.balance-amount {
  font-weight: 600;
  font-variant-numeric: tabular-nums;
  color: var(--brand-deep);
}

.balance-chip.low .balance-dot {
  background: #e6a23c;
}

.balance-chip.low .balance-amount {
  color: #d48806;
}

.balance-chip.error .balance-dot {
  background: #c0c4cc;
}

.balance-chip.error .balance-amount {
  color: var(--muted);
}

.user-chip {
  display: flex;
  align-items: center;
  gap: 8px;
  cursor: pointer;
  padding: 4px 8px 4px 4px;
  background: none;
  border: 1px solid transparent;
  font: inherit;
  border-radius: 999px;
  transition: background 0.15s;
}

.user-chip:hover {
  background: #f4f8f6;
}

.avatar {
  background: var(--brand);
  font-size: 13px;
}

.user-name {
  font-size: 13px;
  color: var(--ink-2);
}

.main {
  padding: 28px;
  overflow-y: auto;
  background: var(--bg);
}

</style>
