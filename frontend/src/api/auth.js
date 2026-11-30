import request from './request'

export const login = (data) => request.post('/auth/login', data)
export const getMe = () => request.get('/auth/me')
export const updateNickname = (nickname) => request.patch('/auth/me', { nickname })
export const createMember = (data) => request.post('/auth/members', data)
export const listUsers = () => request.get('/auth/users')
export const updateUser = (id, data) => request.put(`/auth/users/${id}`, data)
export const setUserStatus = (id, disabledUntil) => request.put(`/auth/users/${id}/status`, {
  disabled_until: disabledUntil,
})
export const changePassword = (data) => request.post('/auth/change-password', data)
export const logout = () => request.post('/auth/logout', null, { timeout: 3000 })
