import { defineStore } from 'pinia'
import * as authApi from '../api/auth'

function readAdmin() {
  try {
    return JSON.parse(localStorage.getItem('guiwei_admin') || 'null')
  } catch {
    return null
  }
}

export const useAuthStore = defineStore('auth', {
  state: () => ({
    token: localStorage.getItem('guiwei_token') || '',
    admin: readAdmin(),
  }),
  getters: {
    isAdmin: (state) => state.admin?.role === "admin",
    isLoggedIn: (state) => Boolean(state.token),
    adminName: (state) => state.admin?.nickname || state.admin?.username || '管理员',
  },
  actions: {
    setAdmin(admin) {
      this.admin = admin
      localStorage.setItem('guiwei_admin', JSON.stringify(admin || {}))
    },
    async login(form) {
      const data = await authApi.login(form)
      this.token = data.token
      localStorage.setItem('guiwei_token', data.token)
      this.setAdmin(data.admin)
      return data
    },
    async fetchMe() {
      const token = this.token
      const admin = await authApi.getMe()
      if (this.token === token) this.setAdmin(admin)
      return admin
    },
    async updateNickname(nickname) {
      const token = this.token
      const admin = await authApi.updateNickname(nickname)
      if (this.token === token) this.setAdmin(admin)
    },
    logout() {
      this.token = ''
      this.admin = null
      localStorage.removeItem('guiwei_token')
      localStorage.removeItem('guiwei_admin')
    },
  },
})
