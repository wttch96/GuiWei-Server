const choices = [
  ['home', '房屋', '🏠'],
  ['toilet', '卫生间 / 马桶', '🚽'],
  ['kitchen', '厨房', '🍳'],
  ['living', '客厅', '🛋️'],
  ['bedroom', '卧室', '🛏️'],
  ['dining', '餐厅', '🍽️'],
  ['study', '书房', '📚'],
  ['laundry', '洗衣房', '🧺'],
  ['balcony', '阳台', '🪴'],
  ['garage', '车库', '🚗'],
  ['entry', '门厅', '🚪'],
  ['box', '收纳盒', '📦'],
  ['drawer', '抽屉', '🗃️'],
  ['cabinet', '柜子', '🗄️'],
  ['wardrobe', '衣柜', '👕'],
  ['books', '书架', '📚'],
  ['shoes', '鞋柜', '👟'],
  ['fridge', '冰箱', '🧊'],
  ['shower', '淋浴', '🚿'],
  ['bath', '浴缸', '🛁'],
  ['washer', '洗衣机', '🫧'],
  ['basket', '篮筐', '🧺'],
  ['medicine', '药箱', '🩹'],
  ['tools', '工具箱', '🧰'],
  ['luggage', '行李箱', '🧳'],
]
const icons = new Map(choices.map(([key, , glyph]) => [key, glyph]))

export const LOCATION_ICON_OPTIONS = [
  { value: '', label: '按名称自动选择' },
  ...choices.map(([value, title, glyph]) => ({ value, label: `${glyph} ${title}` })),
]

export function locationGlyph(key, fallback) {
  return icons.get(key) || icons.get(fallback)
}
