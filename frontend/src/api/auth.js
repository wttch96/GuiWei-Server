import request from './request'

export const login = (data) => request.post('/auth/login', data)
export const getMe = () => request.get('/auth/me')
export const createMember = (data) => request.post('/auth/members', data)
export const changePassword = (data) => request.post('/auth/change-password', data)
