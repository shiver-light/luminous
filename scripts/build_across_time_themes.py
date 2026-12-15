#!/usr/bin/env python3
"""Build the 100 Half Frame and 100 Double Exposure paired prompt catalogs."""

from __future__ import annotations

import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUT_DIR = ROOT / "shared/inspiration/themes"

HALF_FRAME_RAW = [
    # 5.1 光与影
    ("light", "lightShadow", "光影", "LIGHT AND SHADOW", "光", "影"),
    ("light", "dayNight", "昼夜", "DAY AND NIGHT", "白昼", "夜晚"),
    ("light", "brightDark", "明暗", "BRIGHT AND DARK", "明亮", "昏暗"),
    ("light", "afterglow", "余晖", "AFTERGLOW", "第一束光", "最后一束光"),
    ("space", "windowFrame", "窗边", "WINDOW LIGHT", "窗内", "窗外"),
    ("light", "againstLight", "逆光", "AGAINST THE LIGHT", "顺光", "逆光"),
    ("contrast", "silhouettePair", "轮廓", "SILHOUETTE", "实物", "剪影"),
    ("light", "lightsPair", "灯火", "LIGHTS", "自然光", "人造光"),
    ("light", "sunShadow", "阴晴", "WEATHER", "阳光", "阴影"),
    ("contrast", "mirrorPair", "倒影", "REFLECTION", "真实", "镜像"),
    # 5.2 时间与变化
    ("time", "timeFlow", "时间", "TIME", "昨天", "今天"),
    ("time", "morningStart", "清晨", "MORNING", "醒来", "出发"),
    ("time", "duskShift", "黄昏", "DUSK", "日落之前", "日落之后"),
    ("time", "newOld", "岁月", "YEARS", "崭新", "陈旧"),
    ("time", "seasons", "季节", "SEASONS", "生长", "凋零"),
    ("time", "beforeAfter", "变化", "CHANGE", "改变之前", "改变之后"),
    ("time", "busyIdle", "日常", "EVERYDAY", "忙碌", "空闲"),
    ("time", "waitingPair", "等待", "WAITING", "尚未到来", "已经离开"),
    ("motion", "stillFlow", "片刻", "MOMENT", "静止", "流动"),
    ("time", "memoryPair", "记忆", "MEMORY", "曾经", "现在"),
    # 5.3 空间与距离
    ("distance", "nearFar", "距离", "DISTANCE", "远方", "身边"),
    ("space", "indoorOutdoor", "空间", "SPACE", "室内", "室外"),
    ("space", "upDown", "高低", "HEIGHT", "抬头", "低头"),
    ("distance", "depthPair", "深浅", "DEPTH", "近处", "远处"),
    ("space", "insideOutside", "边界", "BOUNDARY", "里面", "外面"),
    ("space", "cityView", "城市", "CITY", "高处", "街道"),
    ("space", "leftRight", "方向", "DIRECTION", "左边", "右边"),
    ("space", "centerEdge", "角落", "CORNER", "中央", "边缘"),
    ("space", "narrowWide", "开阔", "OPEN SPACE", "狭窄", "宽广"),
    ("space", "doorPair", "门", "DOOR", "门前", "门后"),
    # 5.4 色彩与温度
    ("temperature", "coolWarm", "温度", "TEMPERATURE", "冷", "暖", ["#6B8A9E", "#D4886A"]),
    ("color", "redBlue", "红蓝", "RED AND BLUE", "红色", "蓝色", ["#C45B4D", "#4A7298"]),
    ("color", "blackWhite", "黑白", "BLACK AND WHITE", "黑色", "白色", ["#222422", "#EFECE4"]),
    ("color", "yellowPurple", "互补", "COMPLEMENTARY", "黄色", "紫色", ["#DEC068", "#7A648C"]),
    ("color", "greenBrown", "自然", "NATURE", "绿色", "棕色", ["#678566", "#8B6F52"]),
    ("color", "blueGray", "天空", "SKY", "蓝色", "灰色", ["#688EAE", "#9EA5A8"]),
    ("color", "intensityPair", "浓淡", "INTENSITY", "浓烈", "清淡", ["#A64A3E", "#DFCFC7"]),
    ("color", "monoMulti", "色彩", "COLOR", "单色", "多彩", ["#565B57", "#C58D67"]),
    ("color", "springAutumn", "春秋", "SPRING AND AUTUMN", "嫩绿", "金黄", ["#9EB981", "#D7AE4F"]),
    ("color", "twilightColor", "暮色", "TWILIGHT", "橙色", "深蓝", ["#D88557", "#2B4162"]),
    # 5.5 人与关系
    ("relation", "approachLeave", "相遇", "ENCOUNTER", "靠近", "离开"),
    ("relation", "oneTwo", "陪伴", "TOGETHER", "一个人", "两个人"),
    ("relation", "presencePair", "存在", "PRESENCE", "有人", "无人"),
    ("relation", "frontBack", "背影", "FROM BEHIND", "正面", "背面"),
    ("relation", "gazePair", "目光", "GAZE", "看见", "被看见"),
    ("relation", "connectSplit", "联系", "CONNECTION", "相连", "分开"),
    ("relation", "familiarStrange", "陌生", "STRANGERS", "熟悉", "陌生"),
    ("relation", "sameDiff", "相似", "RESEMBLANCE", "相同", "不同"),
    ("relation", "tenderness", "温柔", "TENDERNESS", "一双手", "一件小事"),
    ("relation", "yourMyPlace", "位置", "PLACE", "你的位置", "我的位置"),
    # 5.6 情绪与感受
    ("emotion", "tenseRelax", "呼吸", "BREATH", "紧张", "放松"),
    ("emotion", "joyCalm", "情绪", "MOOD", "快乐", "平静"),
    ("emotion", "loudQuiet", "声音", "SOUND", "喧嚣", "安静"),
    ("emotion", "shelterOpen", "安全感", "SHELTER", "遮蔽", "敞开"),
    ("emotion", "aloneGroup", "孤独", "SOLITUDE", "独自", "成群"),
    ("emotion", "waitArrive", "期待", "EXPECTATION", "等待", "到来"),
    ("emotion", "haveLose", "留白", "BLANK SPACE", "拥有", "失去"),
    ("emotion", "awakeHaze", "梦境", "DREAM", "清醒", "朦胧"),
    ("emotion", "hideOpen", "心事", "THOUGHTS", "藏起来", "展开"),
    ("emotion", "boundFree", "自由", "FREEDOM", "束缚", "自由"),
    # 5.7 物体与材质
    ("texture", "roughSmooth", "质感", "TEXTURE", "粗糙", "光滑"),
    ("texture", "hardSoft", "坚柔", "HARD AND SOFT", "坚硬", "柔软"),
    ("texture", "dryWet", "干湿", "DRY AND WET", "干燥", "潮湿"),
    ("texture", "clearOpaque", "透明", "TRANSPARENCY", "透明", "不透明"),
    ("contrast", "lightHeavy", "重量", "WEIGHT", "轻盈", "沉重"),
    ("geometry", "circleSquare", "形状", "SHAPE", "圆形", "方形"),
    ("geometry", "lineCurve", "线条", "LINES", "直线", "曲线"),
    ("geometry", "orderChaos", "秩序", "ORDER", "整齐", "混乱"),
    ("geometry", "wholeBroken", "完整", "WHOLE", "完整", "破碎"),
    ("texture", "woodMetal", "表面", "SURFACE", "木头", "金属"),
    # 5.8 城市与自然
    ("nature", "buildingPlant", "城市森林", "URBAN FOREST", "建筑", "植物"),
    ("nature", "skyEarth", "天地", "EARTH AND SKY", "天空", "地面"),
    ("nature", "waterLand", "水岸", "WATERSIDE", "水面", "陆地"),
    ("nature", "plantAnimal", "生命", "LIFE", "植物", "动物"),
    ("nature", "treeEave", "遮蔽", "COVER", "树下", "屋檐下"),
    ("space", "streetPair", "街道", "STREET", "路口", "尽头"),
    ("space", "homeCity", "生活", "LIVING", "家中", "城市"),
    ("motion", "windLeaves", "风", "WIND", "静止的叶子", "摇动的枝条"),
    ("geometry", "denseSparse", "繁简", "COMPLEXITY", "密集", "稀疏"),
    ("nature", "manNature", "自然秩序", "NATURAL ORDER", "人工", "天然"),
    # 5.9 行动与散步
    ("walk", "departReturn", "偶然", "BY CHANCE", "出发", "归来"),
    ("walk", "journeyPath", "路途", "JOURNEY", "来时的路", "去时的路"),
    ("walk", "turnAround", "转身", "TURN AROUND", "前方", "身后"),
    ("walk", "walkingPair", "行走", "WALKING", "脚下", "远方"),
    ("walk", "crossroads", "岔路", "CROSSROADS", "向左", "向右"),
    ("walk", "reunionWalk", "重逢", "REUNION", "第一次经过", "再次经过"),
    ("walk", "stayPass", "停留", "STAY", "路过", "停下"),
    ("walk", "orientWalk", "方向感", "ORIENTATION", "走出去", "走回来"),
    ("walk", "wanderingPair", "漫游", "WANDERING", "熟悉的路", "陌生的路"),
    ("walk", "destinationPair", "终点", "DESTINATION", "起点", "终点"),
    # 5.10 故事与诗意
    ("story", "beginEnd", "故事", "STORY", "开始", "结束"),
    ("story", "echoPair", "回声", "ECHO", "我看见的", "我想念的"),
    ("story", "parallelWorld", "平行", "PARALLEL", "我的世界", "另一个世界"),
    ("story", "diaryPair", "日记", "DIARY", "今天之前", "今天之后"),
    ("story", "farewellPair", "告别", "FAREWELL", "留下", "带走"),
    ("story", "secretPair", "秘密", "SECRET", "看得见的", "看不见的"),
    ("story", "giftPair", "礼物", "GIFT", "收到", "送出"),
    ("story", "passingPair", "经过", "PASSING", "正在发生", "已经发生"),
    ("story", "otherSide", "另一面", "OTHER SIDE", "表面", "背后"),
    ("story", "tomorrowPair", "明天", "TOMORROW", "此刻", "后来"),
]

DOUBLE_EXPOSURE_RAW = [
    # 6.1 人与自然
    ("overlap", "portraitNature", "共生", "SYMBIOSIS", "人物剪影", "树木", "第一张尽量选择轮廓清晰的主体。"),
    ("overlap", "handBloom", "生长", "GROWTH", "一只手", "花朵", "第二张让花朵纹理落在剪影之中。"),
    ("overlap", "bodyWind", "呼吸", "BREATH", "身体轮廓", "风中的植物", "留出少量暗部让植物线条透出。"),
    ("overlap", "profileLeaves", "森林", "FOREST", "人物侧脸", "茂密的枝叶", "侧脸剪影配合枝叶叠加更有层次。"),
    ("overlap", "backWater", "海岸", "COAST", "背影", "水面", "尝试让水面反光穿过背影轮廓。"),
    ("overlap", "bloomSilhouette", "盛开", "BLOOM", "人物轮廓", "盛开的花", None),
    ("overlap", "shoulderGrass", "荒野", "WILDERNESS", "肩膀的轮廓", "草地", None),
    ("overlap", "palmSprout", "春天", "SPRING", "手掌", "新芽", None),
    ("overlap", "backLeaves", "秋天", "AUTUMN", "背影", "落叶", None),
    ("overlap", "shadowBark", "自然之中", "WITHIN NATURE", "人的影子", "树皮纹理", "第二张尝试寻找具有纹理的画面。"),
    # 6.2 人与城市
    ("city", "portraitTowers", "城市之中", "INSIDE THE CITY", "人物剪影", "高楼", "第一张尽量选择轮廓清晰的主体。"),
    ("city", "neonProfile", "霓虹", "NEON", "侧脸", "夜晚灯光", "暗处留白，让夜晚灯光在画面里浮现。"),
    ("city", "personStreet", "人群", "CROWD", "一个人", "街道", None),
    ("city", "wayHome", "归途", "WAY HOME", "背影", "路灯", None),
    ("city", "skylinePortrait", "远方", "FAR AWAY", "人物轮廓", "天际线", None),
    ("city", "handsWindow", "回家", "HOME", "一双手", "窗户", None),
    ("city", "sleeplessNight", "无眠", "SLEEPLESS", "闭上的眼睛", "城市夜景", None),
    ("city", "pedestrianLines", "穿行", "PASSING THROUGH", "行人的影子", "建筑线条", None),
    ("city", "islandLights", "孤岛", "ISLAND", "一个人", "城市灯火", None),
    ("city", "dwellingHouse", "居住", "DWELLING", "人物轮廓", "房屋", None),
    # 6.3 建筑与自然
    ("architecture", "towersLeaves", "城市森林", "URBAN FOREST", "高楼", "树叶", None),
    ("architecture", "dreamClouds", "梦境", "DREAMSCAPE", "建筑轮廓", "云朵", "尝试让轻盈的云落在硬朗建筑边缘。"),
    ("architecture", "wallVines", "蔓延", "SPREAD", "墙壁", "藤蔓", None),
    ("architecture", "rooftopSky", "屋顶", "ROOFTOP", "屋顶", "天空", None),
    ("architecture", "windowFlower", "穿透", "THROUGH", "窗框", "花朵", None),
    ("architecture", "doorBranch", "侵入", "INVASION", "门框", "树枝", None),
    ("architecture", "buildingGrass", "绿洲", "OASIS", "建筑", "草地", None),
    ("architecture", "stairsTrunk", "城市之树", "CITY TREE", "楼梯", "树干", None),
    ("architecture", "archMountain", "风景", "LANDSCAPE", "建筑剪影", "山的轮廓", None),
    ("architecture", "gapPlant", "缝隙", "GAP", "两栋建筑之间", "植物", None),
    # 6.4 光与黑暗
    ("cosmos", "darkPoints", "宇宙", "COSMOS", "黑暗中的轮廓", "点点灯光", "第一张保持深色背景，第二张寻找点状光亮。"),
    ("cosmos", "darkLamps", "星河", "STARS", "深色物体", "夜晚的灯", None),
    ("light", "shadowBeam", "微光", "GLIMMER", "阴影", "一束光", None),
    ("cosmos", "blackHeadlights", "黑夜", "NIGHT", "黑色背景中的物体", "车灯", None),
    ("light", "tallLamp", "灯塔", "LIGHTHOUSE", "高处的轮廓", "灯光", None),
    ("cosmos", "bokehDark", "光斑", "BOKEH", "暗色轮廓", "失焦光点", None),
    ("cosmos", "sparkWarm", "火花", "SPARK", "深色表面", "暖色灯火", None),
    ("light", "moonTreeLamp", "月光", "MOONLIGHT", "夜晚的树", "一盏灯", None),
    ("light", "dawnLight", "曙光", "DAWN", "黑暗", "晨光", None),
    ("cosmos", "galaxyClothes", "银河", "GALAXY", "黑色衣物", "城市光点", None),
    # 6.5 水与流动
    ("water", "stillWater", "流动", "FLOW", "静止的物体", "流动的水", None),
    ("water", "shoreRipple", "潮汐", "TIDE", "岸边的轮廓", "波纹", None),
    ("water", "windowRain", "雨季", "RAINY SEASON", "窗框", "雨滴", None),
    ("water", "circleRipple", "涟漪", "RIPPLE", "圆形物体", "水面波纹", None),
    ("water", "leafWater", "漂浮", "FLOATING", "一片叶子", "水面", None),
    ("water", "roadStream", "河流", "RIVER", "一条道路", "水流", None),
    ("water", "archReflection", "倒影", "REFLECTION", "建筑", "水中倒影", None),
    ("water", "cupWater", "漫溢", "OVERFLOW", "杯子", "水的纹理", None),
    ("water", "submergeGlint", "潜入", "BENEATH", "深色剪影", "水面反光", None),
    ("water", "mistGlass", "雾", "MIST", "远处的建筑", "朦胧的玻璃", None),
    # 6.6 物体与纹理
    ("texture", "objectRough", "肌理", "TEXTURE", "简单的物体", "粗糙表面", "第二张尝试寻找具有纹理的画面。"),
    ("texture", "circleWood", "年轮", "RINGS", "圆形轮廓", "木纹", None),
    ("texture", "bookLeafShadow", "纸上", "ON PAPER", "一本书", "树叶的影子", None),
    ("texture", "clothLight", "织物", "FABRIC", "一件衣服", "光影纹理", None),
    ("texture", "glassLights", "玻璃", "GLASS", "透明容器", "城市灯光", None),
    ("texture", "clayEarth", "陶土", "CLAY", "陶瓷轮廓", "泥土", None),
    ("texture", "crackTrace", "痕迹", "TRACES", "日常物品", "墙面裂纹", None),
    ("texture", "patinaRust", "时间的纹理", "PATINA", "一件旧物", "生锈的金属", None),
    ("texture", "repeatPattern", "重复", "REPETITION", "单一物体", "重复图案", None),
    ("texture", "layerMaterial", "覆盖", "LAYER", "物体剪影", "一种材质", None),
    # 6.7 几何与抽象
    ("geometry", "horizVert", "交汇", "INTERSECTION", "水平线", "垂直线", None),
    ("geometry", "parallelCurve", "交错", "CROSSING", "平行线", "曲线", None),
    ("geometry", "circleSquare", "圆与方", "CIRCLE AND SQUARE", "圆形", "方形", None),
    ("geometry", "roadSky", "延伸", "EXTENSION", "道路", "天空", None),
    ("geometry", "leftRightSym", "对称", "SYMMETRY", "左侧构图", "右侧构图", None),
    ("geometry", "twoCircles", "重叠", "OVERLAP", "一个圆", "另一个圆", None),
    ("geometry", "gridWindow", "网格", "GRID", "窗户", "树枝", None),
    ("geometry", "nearFarLayer", "层次", "LAYERS", "近处轮廓", "远处风景", None),
    ("geometry", "fractureShape", "断裂", "FRACTURE", "完整形状", "不规则纹理", None),
    ("geometry", "infinityStairs", "无限", "INFINITY", "楼梯", "延伸的道路", None),
    # 6.8 色彩与气氛
    ("color", "blueOrange", "冷暖", "WARM AND COOL", "蓝色", "橙色", None, ["#4A7298", "#D88557"]),
    ("color", "redBlueViolet", "紫色", "VIOLET", "红色", "蓝色", None, ["#B95450", "#496D9A"]),
    ("color", "twilightWarm", "黄昏", "TWILIGHT", "深色剪影", "暖色天空", None, ["#2F3134", "#D88E5E"]),
    ("color", "summerGreenGold", "夏天", "SUMMER", "绿色植物", "金色阳光", None, ["#5B7E58", "#DFB35C"]),
    ("color", "winterBranchSky", "冬天", "WINTER", "枯枝", "淡色天空", None, ["#665E57", "#B8C7CE"]),
    ("color", "fadedPastel", "褪色", "FADED", "灰色物体", "淡彩纹理", None, ["#8E918F", "#D9C3C7"]),
    ("color", "contrastBW", "对比", "CONTRAST", "黑色轮廓", "白色纹理", None, ["#222422", "#EFECE4"]),
    ("color", "warmIndoor", "暖意", "WARMTH", "深色室内", "暖色灯光", None, ["#2D2622", "#DFA162"]),
    ("color", "oceanWave", "海洋", "OCEAN", "蓝色物体", "波浪纹理", None, ["#3A6587", "#8AB2C2"]),
    ("color", "fireworks", "花火", "FIREWORKS", "暗色背景", "彩色光点", None, ["#1D2024", "#D7926A"]),
    # 6.9 同一空间的变化
    ("spaceTime", "dayNightStreet", "昼夜之间", "BETWEEN DAY AND NIGHT", "白天的街道", "夜晚的街道", "同一角度的两次拍摄会形成时间重叠。"),
    ("spaceTime", "sameWindow", "同一扇窗", "SAME WINDOW", "白天的窗", "夜晚的窗", None),
    ("spaceTime", "twoMoments", "两个时刻", "TWO MOMENTS", "第一次经过", "第二次经过", None),
    ("spaceTime", "cornerReturn", "重返", "RETURN", "一个街角", "同一个街角", None),
    ("spaceTime", "weatherSky", "天气", "WEATHER", "今天的天空", "下一次的天空", None),
    ("spaceTime", "sameTree", "树", "TREE", "一棵树", "同一棵树", None),
    ("spaceTime", "cityBreath", "城市呼吸", "CITY BREATH", "空旷的街道", "热闹的街道", None),
    ("spaceTime", "parallelRoom", "平行世界", "PARALLEL WORLDS", "室内", "室外", None),
    ("spaceTime", "sunsetSunrise", "日落日出", "SUNSET AND SUNRISE", "日落", "日出", None),
    ("spaceTime", "transformSide", "变化", "TRANSFORMATION", "一个地方", "它的另一面", None),
    # 6.10 记忆与诗意
    ("memory", "personPlace", "记忆", "MEMORY", "一个人", "一处风景", None),
    ("memory", "disappearMist", "消失", "DISAPPEAR", "背影", "一片朦胧", None),
    ("memory", "emptySeatSky", "想念", "LONGING", "空着的座位", "一片天空", None),
    ("memory", "roadCloud", "梦游", "SLEEPWALKING", "一条路", "云朵", None),
    ("memory", "oldObjTodayLight", "昨日", "YESTERDAY", "一件旧物", "今天的光", None),
    ("memory", "doorFar", "远行", "DEPARTURE", "一扇门", "远方的风景", None),
    ("memory", "reunionSelf", "重逢", "REUNION", "熟悉的轮廓", "熟悉的地方", None),
    ("memory", "windowSky", "回忆", "RECOLLECTION", "窗户", "天空", None),
    ("memory", "anotherSelf", "另一个我", "ANOTHER SELF", "自己的影子", "喜欢的风景", None),
    ("memory", "outsideTime", "时间之外", "OUTSIDE TIME", "此刻的轮廓", "后来的光", None),
]


def fnv1a_seed(key: str) -> int:
    h = 0xCBF29CE484222325
    for b in key.encode("utf-8"):
        h ^= b
        h = (h * 0x100000001B3) & 0xFFFFFFFFFFFFFFFF
    return (h % 1000000) + 1


def build_half_frame():
    items = []
    for idx, entry in enumerate(HALF_FRAME_RAW):
        vtype, variant, title, eng, first_p, second_p = entry[:6]
        colors = entry[6] if len(entry) > 6 else None
        pid = f"half_{vtype}_{idx + 1:03d}"
        obj = {
            "id": pid,
            "format": "halfFrame",
            "title": title,
            "englishTitle": eng,
            "firstPrompt": first_p,
            "secondPrompt": second_p,
            "visualType": vtype,
            "visualVariant": variant,
            "visualSeed": fnv1a_seed(pid),
            "contentVersion": 1,
        }
        if colors:
            obj["colors"] = colors
        items.append(obj)
    assert len(items) == 100
    assert len({x["id"] for x in items}) == 100
    return items


def build_double_exposure():
    items = []
    for idx, entry in enumerate(DOUBLE_EXPOSURE_RAW):
        vtype, variant, title, eng, first_p, second_p, tip = entry[:7]
        colors = entry[7] if len(entry) > 7 else None
        pid = f"double_{vtype}_{idx + 1:03d}"
        obj = {
            "id": pid,
            "format": "doubleExposure",
            "title": title,
            "englishTitle": eng,
            "firstPrompt": first_p,
            "secondPrompt": second_p,
            "visualType": vtype,
            "visualVariant": variant,
            "visualSeed": fnv1a_seed(pid),
            "contentVersion": 1,
        }
        if tip:
            obj["compositionTip"] = tip
        if colors:
            obj["colors"] = colors
        items.append(obj)
    assert len(items) == 100
    assert len({x["id"] for x in items}) == 100
    return items


def main():
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    hf = build_half_frame()
    de = build_double_exposure()
    (OUT_DIR / "half_frame.json").write_text(json.dumps(hf, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    (OUT_DIR / "double_exposure.json").write_text(json.dumps(de, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"Built {len(hf)} halfFrame and {len(de)} doubleExposure paired prompts.")


if __name__ == "__main__":
    main()
