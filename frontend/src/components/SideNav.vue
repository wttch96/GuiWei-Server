<script setup>
import { computed } from 'vue'
import { useRoute } from 'vue-router'
import { useAuthStore } from '../stores/auth'
import {
  Box,
  Camera,
  Collection,
  Connection,
  DataBoard,
  Document,
  EditPen,
  House,
  MagicStick,
  Picture,
  PriceTag,
  User,
} from '@element-plus/icons-vue'

defineProps({
  collapsed: { type: Boolean, default: false },
})

const route = useRoute()
const auth = useAuthStore()
const groups = [
  {
    title: '库存管理',
    entries: [
      { path: '/dashboard', title: '收纳概览', icon: DataBoard },
      { path: '/rooms', title: '房间与容器', icon: House },
      { path: '/items', title: '物品管理', icon: Box },
      { path: '/categories', title: '物品分类', icon: Collection },
      { path: '/tags', title: '标签管理', icon: PriceTag },
    ],
  },
  {
    title: '识图与助手',
    entries: [
      { path: '/recognize', title: '图片识物', icon: Camera },
      { path: '/photos', title: '图片管理', icon: Picture },
      { path: '/ai', title: 'AI 收纳助手', icon: MagicStick },
    ],
  },
  {
    title: '系统管理',
    entries: [
      { path: '/users', title: '用户管理', icon: User },
      { path: '/ai/prompts', title: 'AI 提示词', icon: EditPen },
      { path: '/logs', title: '操作日志', icon: Document },
      { path: '/tunnel', title: '内网穿透', icon: Connection },
    ],
  },
]
const visibleGroups = computed(() => auth.isAdmin ? groups : groups.map(group => ({
  ...group,
  entries: group.entries.filter(entry => group.title !== '系统管理' && !['/categories', '/tags', '/photos'].includes(entry.path)),
})).filter(group => group.entries.length))
const activeMenu = computed(() => route.path.startsWith('/rooms/') ? '/rooms' : route.path)
</script>

<template>
  <nav class="side-nav" :class="{ collapsed }" aria-label="后台导航">
    <RouterLink class="brand" to="/dashboard" aria-label="归位管理后台">
      <span class="brand-mark"><el-icon :size="21"><Box /></el-icon></span>
      <span v-if="!collapsed" class="brand-text">
        <strong>归位</strong>
        <span>{{ auth.isAdmin ? '管理后台' : '家庭收纳' }}</span>
      </span>
    </RouterLink>

    <div class="nav">
      <div v-for="group in visibleGroups" :key="group.title" class="nav-group">
        <div v-if="!collapsed" class="nav-label">{{ group.title }}</div>
        <RouterLink
          v-for="entry in group.entries"
          :key="entry.path"
          :to="entry.path"
          class="nav-link"
          :class="{ active: activeMenu === entry.path }"
          :aria-current="activeMenu === entry.path ? 'page' : undefined"
          :aria-label="entry.title"
          :title="collapsed ? entry.title : undefined"
        >
          <el-icon><component :is="entry.icon" /></el-icon>
          <span v-if="!collapsed">{{ entry.title }}</span>
        </RouterLink>
      </div>
    </div>
  </nav>
</template>

<style scoped>
.side-nav {
  height: 100%;
  display: flex;
  flex-direction: column;
  background: var(--sidebar);
  overflow: hidden;
}

.brand {
  height: 60px;
  display: flex;
  align-items: center;
  gap: 11px;
  padding: 0 18px;
  flex: none;
  border-bottom: 1px solid #ffffff15;
}

.brand-mark {
  width: 36px;
  height: 36px;
  border-radius: 9px;
  background: var(--brand);
  color: #fff;
  display: grid;
  place-items: center;
  flex: none;
}

.brand-text {
  display: flex;
  align-items: baseline;
  gap: 10px;
  white-space: nowrap;
  color: #95aca5;
  font-size: 11px;
}

.brand-text strong {
  color: #fff;
  font-size: 18px;
  letter-spacing: 0.08em;
}

.nav {
  padding: 12px 12px 18px;
  overflow-y: auto;
  scrollbar-width: thin;
  scrollbar-color: #4b645e transparent;
}

.nav-group + .nav-group {
  margin-top: 20px;
}

.nav-label {
  padding: 6px 11px 8px;
  color: #93aaa3;
  font-size: 11px;
  letter-spacing: 0.05em;
  white-space: nowrap;
}

.nav-link {
  position: relative;
  display: flex;
  align-items: center;
  gap: 10px;
  height: 38px;
  padding: 0 10px;
  margin: 2px 0;
  border: 1px solid transparent;
  border-radius: 7px;
  color: #c1d0cb;
  font-size: 13px;
  white-space: nowrap;
}

.nav-link .el-icon {
  font-size: 17px;
  flex: none;
}

.nav-link:hover {
  color: #fff;
  background: #ffffff0b;
}

.nav-link.active {
  color: #edf9f5;
  border-color: #54877866;
  background: #2c4b42;
  font-weight: 600;
}

.nav-link.active .el-icon {
  color: #8bd2bd;
}

.collapsed .brand {
  padding: 0;
  justify-content: center;
}

.collapsed .nav-link {
  padding: 0;
  justify-content: center;
}

.collapsed .nav-group + .nav-group {
  padding-top: 12px;
  margin-top: 12px;
  border-top: 1px solid #ffffff15;
}
</style>
