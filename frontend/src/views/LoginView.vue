<script setup>
import { reactive, ref } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { ElMessage } from 'element-plus'
import { Box, Lock, User } from '@element-plus/icons-vue'
import { useAuthStore } from '../stores/auth'

const router = useRouter()
const route = useRoute()
const store = useAuthStore()

const formRef = ref()
const loading = ref(false)
const form = reactive({ username: '', password: '' })

const rules = {
  username: [{ required: true, message: '请输入管理员账号', trigger: 'blur' }],
  password: [{ required: true, message: '请输入密码', trigger: 'blur' }],
}

async function submit() {
  if (loading.value || !(await formRef.value.validate().catch(() => false))) return
  loading.value = true
  try {
    await store.login(form)
    ElMessage.success('欢迎回来')
    const redirect = typeof route.query.redirect === 'string' ? route.query.redirect : '/dashboard'
    router.replace(redirect)
  } finally {
    loading.value = false
  }
}
</script>

<template>
  <main class="login-shell">
    <section class="login-panel" aria-labelledby="login-title">
      <div class="brand">
        <span class="brand-mark"><el-icon :size="24"><Box /></el-icon></span>
        <span>归位</span>
      </div>
      <div class="form-card">
        <header class="form-head">
          <h1 id="login-title">登录管理后台</h1>
          <p>使用部署服务器时创建的管理员账号登录。</p>
        </header>
        <el-form
          ref="formRef"
          :model="form"
          :rules="rules"
          label-position="top"
          size="large"
          @submit.prevent="submit"
        >
          <el-form-item label="管理员账号" prop="username">
            <el-input
              v-model="form.username"
              autocomplete="username"
              placeholder="输入账号"
              :prefix-icon="User"
            />
          </el-form-item>
          <el-form-item label="密码" prop="password">
            <el-input
              v-model="form.password"
              type="password"
              autocomplete="current-password"
              show-password
              placeholder="输入密码"
              :prefix-icon="Lock"
            />
          </el-form-item>
          <el-button class="submit" type="primary" native-type="submit" :loading="loading">
            登录
          </el-button>
        </el-form>
      </div>
    </section>
  </main>
</template>

<style scoped>
.login-shell {
  min-height: 100%;
  display: grid;
  place-items: center;
  padding: 48px;
  background: linear-gradient(180deg, var(--sidebar) 0, var(--sidebar) 40%, var(--bg) 40%);
}

.login-panel {
  width: 440px;
  border: 1px solid var(--line);
  border-radius: 12px;
  background: var(--panel);
  box-shadow: 0 20px 55px #182f2626;
  overflow: hidden;
}

.brand {
  display: flex;
  align-items: center;
  gap: 12px;
  height: 69px;
  padding: 0 34px;
  border-bottom: 1px solid var(--line);
  background: #f7faf8;
  font-weight: 650;
  font-size: 18px;
  letter-spacing: 0.08em;
}

.brand-mark {
  display: grid;
  place-items: center;
  width: 38px;
  height: 38px;
  border-radius: 8px;
  color: #fff;
  background: var(--brand);
}

.form-card {
  padding: 30px 34px 36px;
}

.form-head {
  margin-bottom: 24px;
}

.form-head h1 {
  margin: 0;
  font-size: 24px;
  font-weight: 650;
}

.form-head p {
  margin: 7px 0 0;
  color: var(--muted);
  font-size: 13px;
}

.submit {
  width: 100%;
  margin-top: 4px;
}
</style>
