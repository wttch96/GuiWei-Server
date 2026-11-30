"""Stable location icon keys shared by the web and iOS clients."""

ROOM_RULES = (
    ("toilet", ("卫生间", "洗手间", "厕所", "盥洗", "bathroom", "toilet", "restroom")),
    ("kitchen", ("厨房", "kitchen")),
    ("living", ("客厅", "起居室", "living room")),
    ("bedroom", ("卧室", "主卧", "次卧", "bedroom")),
    ("dining", ("餐厅", "饭厅", "dining room")),
    ("study", ("书房", "办公室", "study", "office")),
    ("laundry", ("洗衣房", "laundry")),
    ("balcony", ("阳台", "露台", "balcony")),
    ("garage", ("车库", "garage")),
    ("entry", ("玄关", "门厅", "entryway")),
)

CONTAINER_RULES = (
    ("drawer", ("抽屉", "drawer")),
    ("fridge", ("冰箱", "冷柜", "refrigerator", "fridge")),
    ("medicine", ("药箱", "药柜", "medicine")),
    ("tools", ("工具箱", "工具柜", "toolbox")),
    ("shoes", ("鞋柜", "鞋架", "shoe rack")),
    ("wardrobe", ("衣柜", "衣橱", "wardrobe", "closet")),
    ("books", ("书柜", "书架", "bookcase", "bookshelf")),
    ("cabinet", ("橱柜", "柜子", "电视柜", "柜", "cabinet")),
    ("shower", ("淋浴", "shower")),
    ("bath", ("浴缸", "bathtub")),
    ("washer", ("洗衣机", "washer")),
    ("basket", ("篮", "basket")),
    ("luggage", ("行李箱", "suitcase")),
    ("box", ("箱", "盒", "box")),
)

ICON_KEYS = frozenset({"", "home", "box"} | {key for key, _ in ROOM_RULES + CONTAINER_RULES})


def resolve_icon(icon: str, name: str, *, nickname: str = "", container: bool = False) -> str:
    if icon and icon in ICON_KEYS:
        return icon
    rules = CONTAINER_RULES + ROOM_RULES if container else ROOM_RULES
    names = [value.casefold() for value in (nickname, name) if value]
    for text in names:
        for key, words in rules:
            if any(word in text for word in words):
                return key
    return "box" if container else "home"
