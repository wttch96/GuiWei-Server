(() => {
  const $ = (id) => document.getElementById(id)
  const key = document.querySelector('main').dataset.labelKey
  const storeKey = 'guiwei_container_viewer_token'
  const form = $('sign-in')
  const inventory = $('inventory')
  const notice = $('notice')
  const signOut = $('sign-out')
  const retry = $('retry')
  const prev = $('prev')
  const next = $('next')
  const submit = form.querySelector('button')
  let token = ''
  let busy = false
  let page = 1
  let wantedPage = 1

  try { token = localStorage.getItem(storeKey) || '' } catch { /* storage optional */ }

  function setToken(value) {
    token = value
    try {
      if (value) localStorage.setItem(storeKey, value)
      else localStorage.removeItem(storeKey)
    } catch { /* keep the current tab usable */ }
    signOut.hidden = !token
  }

  async function request(path, options = {}) {
    const response = await fetch(path, {
      cache: 'no-store',
      ...options,
      headers: {
        ...(token ? { Authorization: `Bearer ${token}` } : {}),
        ...options.headers,
      },
    })
    const body = await response.json().catch(() => null)
    if (!response.ok || body?.code !== 0) {
      throw Object.assign(new Error(body?.message || '暂时无法连接归位，请确认已连上家庭网络。'), {
        status: response.status,
      })
    }
    return body.data
  }

  function showLogin(message = '') {
    setToken('')
    $('items').replaceChildren()
    inventory.hidden = true
    retry.hidden = true
    form.reset()
    form.hidden = false
    notice.textContent = message
  }

  async function load(target = 1) {
    if (busy || !token) return
    busy = true
    wantedPage = target
    form.hidden = true
    signOut.hidden = false
    prev.disabled = next.disabled = signOut.disabled = true
    retry.hidden = true
    notice.textContent = '正在加载清单…'
    try {
      const data = await request(`/api/container-labels/${key}?page=${target}`)
      page = data.page
      $('title').textContent = data.name
      $('location').textContent = data.path
      $('count').textContent = data.total ? `共 ${data.total} 条物品记录` : '这个容器里还没有物品。'
      $('items').replaceChildren(...data.items.map((item) => {
        const li = document.createElement('li')
        const name = document.createElement('strong')
        const location = document.createElement('small')
        name.textContent = `${item.name} × ${item.quantity}`
        location.textContent = [item.location_path, item.status_label].filter(Boolean).join(' · ')
        li.append(name, location)
        return li
      }))
      prev.disabled = page <= 1
      next.disabled = page * data.page_size >= data.total
      inventory.hidden = false
      notice.textContent = ''
    } catch (error) {
      if (error.status === 401) showLogin('请重新登录查看此容器。')
      else {
        inventory.hidden = true
        retry.hidden = error.status === 404
        notice.textContent = error.status === 404 ? '此标签已失效或容器已删除，请联系管理员。' : (error.status ? error.message : '暂时无法连接归位，请确认已连上家庭网络。')
      }
    } finally {
      busy = false
      signOut.disabled = false
    }
  }

  form.addEventListener('submit', async (event) => {
    event.preventDefault()
    if (submit.disabled) return
    submit.disabled = true
    const { username, password } = Object.fromEntries(new FormData(form))
    try {
      const data = await request('/api/auth/login', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ username, password }),
      })
      form.reset()
      setToken(data.token)
      await load()
    } catch (error) {
      notice.textContent = error.status ? error.message : '暂时无法连接归位，请确认已连上家庭网络。'
    } finally {
      submit.disabled = false
    }
  })
  prev.addEventListener('click', () => load(page - 1))
  next.addEventListener('click', () => load(page + 1))
  retry.addEventListener('click', () => load(wantedPage))
  signOut.addEventListener('click', () => showLogin())
  window.addEventListener('storage', (event) => {
    if (event.key === storeKey && !event.newValue) location.reload()
  })
  window.addEventListener('pageshow', (event) => {
    if (event.persisted) location.reload()
  })
  if (token) load()
  else showLogin()
})()
