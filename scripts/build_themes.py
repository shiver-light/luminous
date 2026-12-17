#!/usr/bin/env python3
"""Build the checked-in, offline theme catalog from curated category lists."""

import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "shared/inspiration/themes"
BUNDLE = ROOT / "shared/inspiration/prompts.json"
COUNTS = {
    "poetry": 200, "character": 50, "color": 80, "colorPair": 40,
    "geometry": 30, "light": 30, "emotion": 50, "texture": 40,
    "symbol": 20, "perspective": 30, "constraint": 50, "narrative": 100,
    "contrast": 60, "object": 100,
}

WALK_SPEC = [
    # 4.1 turn (10)
    ("walk_turn_001", "turn", "出门，向左转两次。", "doubleLeft", "left", 2, None, None, None),
    ("walk_turn_002", "turn", "下一个路口，向右走。", "singleRight", "right", 1, None, None, None),
    ("walk_turn_003", "turn", "先向左，再向右。", "leftRight", "leftRight", 2, None, None, None),
    ("walk_turn_004", "turn", "在第二个路口改变方向。", "secondTurn", "right", 2, None, None, None),
    ("walk_turn_005", "turn", "今天，从另一边出发。", "singleLeft", "left", 1, None, None, None),
    ("walk_turn_006", "turn", "走到街角，向左。", "cornerLeft", "left", 1, None, None, None),
    ("walk_turn_007", "turn", "选择与你平时相反的方向。", "rightLeft", "rightLeft", 2, None, None, None),
    ("walk_turn_008", "turn", "在第一个岔路口向右。", "forkRight", "right", 1, None, None, None),
    ("walk_turn_009", "turn", "向前走，直到需要转弯。", "forwardUntilTurn", "right", 1, None, None, None),
    ("walk_turn_010", "turn", "今天，试试另一条路。", "zigzag", "leftRight", 3, None, None, None),
    # 4.2 distance (10)
    ("walk_distance_001", "distance", "向前走一百步。", "mediumDistance", "forward", None, 2, None, None),
    ("walk_distance_002", "distance", "走五十步，然后看看四周。", "segmentedDistance", "forward", None, 1, None, None),
    ("walk_distance_003", "distance", "离开这里两百步。", "longDistance", "forward", None, 3, None, None),
    ("walk_distance_004", "distance", "再往前走十步。", "shortDistance", "forward", None, 1, None, None),
    ("walk_distance_005", "distance", "走过三盏路灯。", "threeMarkers", "forward", None, 2, None, "light"),
    ("walk_distance_006", "distance", "走到下一棵树旁。", "shortDistance", "forward", None, 1, None, "tree"),
    ("walk_distance_007", "distance", "经过五扇不同的窗。", "segmentedDistance", "forward", None, 3, None, "window"),
    ("walk_distance_008", "distance", "走到这条街的尽头。", "streetEnd", "forward", None, 3, None, None),
    ("walk_distance_009", "distance", "比平时多走一个街区。", "longDistance", "forward", None, 3, None, None),
    ("walk_distance_010", "distance", "走到下一张长椅旁。", "mediumDistance", "forward", None, 2, None, "bench"),
    # 4.3 duration (10)
    ("walk_duration_001", "duration", "走七分钟，然后停下来。", "arcTick", "forward", None, None, 7, None),
    ("walk_duration_002", "duration", "给自己三分钟的散步。", "arcTick", "forward", None, None, 3, None),
    ("walk_duration_003", "duration", "慢慢走五分钟。", "arcPath", "forward", None, None, 5, None),
    ("walk_duration_004", "duration", "走完一首歌的时间。", "arcWave", "forward", None, None, 4, None),
    ("walk_duration_005", "duration", "用十分钟，离开熟悉的地方。", "arcPath", "forward", None, None, 10, None),
    ("walk_duration_006", "duration", "散步一分钟，然后抬头。", "arcShort", "up", None, None, 1, None),
    ("walk_duration_007", "duration", "走两分钟，看看身边的颜色。", "arcShort", "forward", None, None, 2, None),
    ("walk_duration_008", "duration", "留出十五分钟，漫无目的地走。", "arcLong", "forward", None, None, 15, None),
    ("walk_duration_009", "duration", "在黄昏散一会儿步。", "arcWave", "forward", None, None, 8, None),
    ("walk_duration_010", "duration", "给今天最后五分钟的散步。", "arcTick", "forward", None, None, 5, None),
    # 4.4 reverse (10)
    ("walk_reverse_001", "reverse", "走到第三个路口，回头。", "uTurn", "backward", 3, None, None, None),
    ("walk_reverse_002", "reverse", "走十步，回头看看。", "reverseArrow", "backward", 1, None, None, None),
    ("walk_reverse_003", "reverse", "看看刚刚经过的地方。", "curvedReturn", "backward", 1, None, None, None),
    ("walk_reverse_004", "reverse", "在下一个街角，停下来回头。", "uTurn", "backward", 1, None, None, None),
    ("walk_reverse_005", "reverse", "沿着来时的路走一小段。", "halfCircle", "backward", 1, None, None, None),
    ("walk_reverse_006", "reverse", "走到树下，看看身后。", "curvedReturn", "backward", 1, None, None, "tree"),
    ("walk_reverse_007", "reverse", "重新走一遍刚才的路。", "retracePath", "backward", 2, None, None, None),
    ("walk_reverse_008", "reverse", "转过身，看看被忽略的风景。", "reverseArrow", "backward", 1, None, None, None),
    ("walk_reverse_009", "reverse", "走到下一个转角，再回望。", "halfCircle", "backward", 2, None, None, None),
    ("walk_reverse_010", "reverse", "从相反的方向看这条街。", "uTurn", "backward", 1, None, None, None),
    # 4.5 explore (10)
    ("walk_explore_001", "explore", "去一条从未走过的街。", "fork", "right", 1, None, None, None),
    ("walk_explore_002", "explore", "去一个平时不会停留的地方。", "openStreet", "forward", None, None, None, None),
    ("walk_explore_003", "explore", "寻找一条陌生的小路。", "unknownPath", "left", 1, None, None, None),
    ("walk_explore_004", "explore", "去看看街道的另一端。", "openStreet", "forward", None, None, None, None),
    ("walk_explore_005", "explore", "走进一片陌生的街区。", "threeWays", "right", 2, None, None, None),
    ("walk_explore_006", "explore", "寻找附近一处安静的角落。", "wandering", "left", 1, None, None, None),
    ("walk_explore_007", "explore", "去一个你一直好奇的地方。", "fork", "left", 1, None, None, None),
    ("walk_explore_008", "explore", "重新认识家附近的一条路。", "unknownPath", "right", 1, None, None, None),
    ("walk_explore_009", "explore", "寻找一个没有去过的街角。", "threeWays", "left", 2, None, None, None),
    ("walk_explore_010", "explore", "走向一个没有计划的地方。", "wandering", "forward", None, None, None, None),
    # 4.6 seek (10)
    ("walk_seek_001", "seek", "找到离你最近的一片水。", "seekTarget", "forward", None, None, None, "water"),
    ("walk_seek_002", "seek", "去寻找一棵特别的树。", "seekTarget", "forward", None, None, None, "tree"),
    ("walk_seek_003", "seek", "寻找一扇蓝色的门。", "seekTarget", "forward", None, None, None, "door"),
    ("walk_seek_004", "seek", "去寻找一片落在地上的光。", "seekTarget", "forward", None, None, None, "light"),
    ("walk_seek_005", "seek", "寻找附近最旧的东西。", "seekTarget", "forward", None, None, None, "old"),
    ("walk_seek_006", "seek", "找到一张空着的长椅。", "seekTarget", "forward", None, None, None, "bench"),
    ("walk_seek_007", "seek", "寻找一面有故事的墙。", "seekTarget", "forward", None, None, None, "wall"),
    ("walk_seek_008", "seek", "去寻找一处倒影。", "seekTarget", "forward", None, None, None, "reflection"),
    ("walk_seek_009", "seek", "找到一朵正在开放的花。", "seekTarget", "forward", None, None, None, "flower"),
    ("walk_seek_010", "seek", "去寻找一扇亮着灯的窗。", "seekTarget", "forward", None, None, None, "window"),
    # 4.7 follow (10)
    ("walk_follow_001", "follow", "朝着有阳光的地方走。", "sunlight", "forward", None, None, None, "light"),
    ("walk_follow_002", "follow", "沿着树影走一段路。", "shadow", "forward", None, None, None, "tree"),
    ("walk_follow_003", "follow", "跟着风的方向走一会儿。", "wind", "right", None, None, None, None),
    ("walk_follow_004", "follow", "沿着一面墙慢慢走。", "wall", "forward", None, None, None, "wall"),
    ("walk_follow_005", "follow", "顺着一排树向前。", "trees", "forward", None, None, None, "tree"),
    ("walk_follow_006", "follow", "沿着光与影的边界走。", "lightBoundary", "forward", None, None, None, None),
    ("walk_follow_007", "follow", "朝天空最开阔的地方走。", "openSky", "up", None, None, None, None),
    ("walk_follow_008", "follow", "沿着落叶最多的小路走。", "wind", "left", None, None, None, None),
    ("walk_follow_009", "follow", "跟着一条延伸的线。", "line", "forward", None, None, None, None),
    ("walk_follow_010", "follow", "向着有花的方向走。", "sunlight", "right", None, None, None, "flower"),
    # 4.8 pause (10)
    ("walk_pause_001", "pause", "在平时路过的地方停一分钟。", "quietPause", "forward", None, None, 1, None),
    ("walk_pause_002", "pause", "找一张长椅，坐一会儿。", "benchPause", "forward", None, None, None, "bench"),
    ("walk_pause_003", "pause", "在树下停留三分钟。", "quietPause", "forward", None, None, 3, "tree"),
    ("walk_pause_004", "pause", "找一个安静的角落。", "cornerPause", "left", None, None, None, None),
    ("walk_pause_005", "pause", "在熟悉的地方多待一分钟。", "quietPause", "forward", None, None, 1, None),
    ("walk_pause_006", "pause", "停下来，看看头顶。", "skyPause", "up", None, None, None, None),
    ("walk_pause_007", "pause", "在一片影子里站一会儿。", "cornerPause", "forward", None, None, None, None),
    ("walk_pause_008", "pause", "找一个能看见天空的地方。", "skyPause", "up", None, None, None, None),
    ("walk_pause_009", "pause", "在街角等一阵风。", "cornerPause", "right", None, None, None, None),
    ("walk_pause_010", "pause", "坐下来，看看来往的世界。", "benchPause", "forward", None, None, None, "bench"),
    # 4.9 detour (10)
    ("walk_detour_001", "detour", "今天，绕一点远路。", "semicircleDetour", "right", 1, None, None, None),
    ("walk_detour_002", "detour", "换一条回家的路。", "eccentricLoop", "left", 2, None, None, None),
    ("walk_detour_003", "detour", "绕着一个街区走一圈。", "blockLoop", "right", 4, None, None, None),
    ("walk_detour_004", "detour", "绕过平时经过的那条街。", "semicircleDetour", "left", 2, None, None, None),
    ("walk_detour_005", "detour", "从另一条路回到这里。", "eccentricLoop", "right", 2, None, None, None),
    ("walk_detour_006", "detour", "给回家的路增加五分钟。", "semicircleDetour", "right", 1, None, 5, None),
    ("walk_detour_007", "detour", "绕着附近的公园走一小段。", "organicLoop", "left", 2, None, None, "tree"),
    ("walk_detour_008", "detour", "选择一条稍远的路。", "eccentricLoop", "left", 1, None, None, None),
    ("walk_detour_009", "detour", "绕到一座建筑的另一面。", "blockLoop", "left", 3, None, None, None),
    ("walk_detour_010", "detour", "走一条不赶时间的路。", "organicLoop", "right", 2, None, None, None),
    # 4.10 chance (10)
    ("walk_chance_001", "chance", "在下一个路口，凭直觉选择。", "organicDrift", "right", 1, None, None, None),
    ("walk_chance_002", "chance", "今天，让脚步决定方向。", "dottedDrift", "left", 2, None, None, None),
    ("walk_chance_003", "chance", "向第一眼喜欢的方向走。", "openArcDrift", "right", 1, None, None, None),
    ("walk_chance_004", "chance", "走到你突然想停下来的地方。", "softStopDrift", "forward", None, None, None, None),
    ("walk_chance_005", "chance", "选择一条看起来有趣的路。", "branchedDrift", "left", 1, None, None, None),
    ("walk_chance_006", "chance", "走向一处吸引你的颜色。", "openArcDrift", "left", 1, None, None, None),
    ("walk_chance_007", "chance", "让一阵风改变你的路线。", "dottedDrift", "right", 2, None, None, None),
    ("walk_chance_008", "chance", "暂时忘记目的地。", "organicDrift", "forward", None, None, None, None),
    ("walk_chance_009", "chance", "去一个此刻想到的地方。", "branchedDrift", "right", 1, None, None, None),
    ("walk_chance_010", "chance", "再往前一点，也许会有不同。", "softStopDrift", "forward", None, None, None, None),
]

def fnv1a_64_signed(text: str) -> int:
    h = 0xCBF29CE484222325
    for b in text.encode("utf-8"):
        h ^= b
        h = (h * 0x100000001B3) & 0xFFFFFFFFFFFFFFFF
    if h >= (1 << 63):
        h -= (1 << 64)
    return h
GROUPS = {
    "colorPair": "color", "character": "other", "perspective": "other",
    "contrast": "other", "object": "other",
}
GUIDANCE = {
    "poetry": [
        "从熟悉的地方重新开始观察。", "让这一刻的光线替你说话。", "留意那些差点错过的细节。",
        "试着从更低的位置看它。", "给画面留一点安静的空间。", "在寻常的路上等待一次相遇。",
        "不急于解释，先看见它。", "把今天的变化轻轻留下。", "换一个距离，感受它的轮廓。",
        "寻找能与这个词相互照应的景象。", "让边缘也成为故事的一部分。", "观察它如何与周围相处。",
    ],
    "character": [
        "让这个字在今天找到自己的形状。", "试着用一处细节回应它。", "不必直译，寻找属于你的理解。",
        "给这个字留一个安静的画面。", "从光、影或距离中寻找线索。",
    ],
    "color": [
        "在今天的世界里，寻找这一抹颜色。", "留意它藏在自然或日常物件里的方式。",
        "不必精确匹配色值，找到相近的心情即可。", "让这抹颜色成为画面的线索。",
    ],
    "colorPair": [
        "寻找两种颜色相遇的一瞬。", "让冷暖或明暗在同一画面里对话。",
        "不必精确匹配色值，观察它们的关系。", "试着让两种色彩各自保留位置。",
    ],
    "geometry": ["寻找形状在日常里的意外出现。", "观察线条如何分割空间。", "让构图回应这个形状。"],
    "light": ["等待光线改变熟悉的事物。", "留意明暗交界处的细节。", "让光成为画面的主角。"],
    "emotion": ["不必拍下人物，也能表达这种心情。", "让颜色和距离替你描述它。", "寻找这一情绪在日常里的痕迹。"],
    "texture": ["靠近一点，看看表面留下了什么。", "让触感通过光线被看见。", "观察时间如何改变质地。"],
    "symbol": ["它可以是数量、形状，也可以是真实的符号。", "试着用画面回应这个符号。", "让一个简单记号成为今天的线索。"],
    "perspective": ["换一个位置，重新认识熟悉的场景。", "让距离改变你看到的关系。", "从不常使用的角度开始。"],
    "constraint": ["把限制当作一次温柔的实验。", "在规则之内寻找新的自由。", "不必勉强，选择安全而熟悉的地方。"],
    "narrative": ["不必回答问题，让画面保留悬念。", "试着留下一个故事的开头。", "让今天的一处细节成为答案。"],
    "contrast": ["让两种不同的存在进入同一画面。", "观察它们如何相遇、分离或共处。", "用距离与光线表达这种关系。"],
    "object": ["让普通事物拥有被认真观看的一刻。", "留意它与光线、空间和时间的关系。", "从熟悉物件里找到新的角度。"],
}


def split(text):
    return [item.strip() for item in text.strip().split("|") if item.strip()]


POETRY = split("""
枝叶的另一面|时间的褶皱|世界遗忘的角落|没说出口的话|黄昏的边界|平凡中的微光|一场无声的告别|雨停以后的街道|光落下的地方|风经过的痕迹|
一把空着的椅子|窗边的第二个季节|有些事仍在生长|归途上的一盏灯|未完成的夏天|远处有人在等|那些缓慢的告别|小小的抵抗|被日光保存的瞬间|安静也有形状|
路过自己的影子|暮色里的回声|一寸未被占据的空间|屋檐下的秘密|尚未抵达的远方|把夜晚留给灯|旧日子的颜色|一场没有观众的表演|站在风里的人|留在原处的温柔|
透明的等待|一条路的尽头|生活没有说完的句子|破晓之前|午后短暂的宁静|天空为谁打开|反方向的旅程|沿着影子回家|变化从这里开始|迟来的春天|
不属于任何人的角落|被季节借走的颜色|一封没有寄出的信|街灯刚刚亮起|藏在缝隙里的日常|海风不在的城市|一种轻轻的靠近|雨里的第二种声音|边缘也值得被看见|失而复得的明亮|
门外的另一个世界|老墙记得什么|当树影走过楼梯|一条小路的记忆|黄叶落下之前|清晨尚未命名|谁把窗打开了|远近之间|一个人留下的空位|把沉默摆在桌上|
光替我们停留|慢一点的时钟|一杯水里的天空|风把话带到哪里|未曾注意的方向|日子里的细小裂纹|昨天留下的轮廓|走廊尽头的光|温柔地偏离轨道|一朵云的去处|
那些不再崭新的东西|被雨洗过的名字|等待下一班车|转角处的片刻|水面比天空更安静|一扇窗的两种天气|此刻仍然开放|长椅与路过的人|暮色未尽|可以暂时停下的地方|
时间慢慢经过这里|距离产生的诗|回声落在墙上|一天里最轻的声音|冬天留下的暖意|雨后的第一束光|人群之外|光照不到的美|沿途的微小证据|被遗忘的花瓶|
不需要解释的相遇|风起时的形状|没有名字的风景|今天最后一片亮色|屋顶以上的生活|鞋尖前的一步|影子比人先到|花开在无人处|把空白还给天空|世界轻轻倾斜|
一件事物的背面|傍晚的暂停键|被折叠的远方|从这里看过去|没有答案的门|一段路的呼吸|旧照片之外|水声穿过石头|即将消失的亮光|把寻常变成纪念|
日光移动的速度|尚未说再见|隔着玻璃的天气|小路忽然转弯|三点钟的影子|风吹乱了秩序|被墙挡住的春天|一束花的方向|安静的反面|好像曾经来过|
有人停在这里|光影之间的距离|昨夜的雨还在|时间没有带走它|一段被省略的故事|窗台上的季节|路面上的星星|留给明天的位置|小小的失落|刚好经过的云|
慢慢靠近的夜|一条线的另一端|记忆中的门牌|没能走完的楼梯|在树下等风|两种安静相遇|生活的边角料|原来这里有光|即将发生的事|留在身后的颜色|
一只杯子的旅程|没有舞台的主角|日落之后还有什么|被雨困住的时间|向左走的光|久未打开的窗|今天与昨天之间|一朵花如何告别|城市里的低语|世界仍有空隙|
抬头之前|门把手上的岁月|看不见的拥抱|一张纸的重量|逆着人流的影子|暮色收起的声音|小城的午睡|风从建筑间穿过|不必完整的美|刚好能被记住|
离开以后留下什么|一个角落的清晨|白色之外|雨水记录的路线|走向光的背面|某个普通的星期四|愿意被等待的事物|石头也会变老|把远方放近一点|安静地出现|
被时间磨圆的边|藏在叶脉里的路|城市最柔软的一面|未曾到过的对岸|恰好有人经过|长长的下午|从阴影里长出光|一扇门的犹豫|生活继续向前|不急着结束|
轻轻放下的一天|谁的背影经过|在最短的路上绕远|水与岸的约定|阳光还没离开|一处没有被填满|小小的重逢|寻找一段慢时间|从缝隙看见海|仍在路上的故事|
像第一次那样看|风里的未完成|日子有自己的纹理|某处正在变亮|无声的邀请|保持一点距离|给普通事物一个特写|天色尚早|慢慢成为今天|将瞬间还给自己
""")

CHARACTER = split("""
间|静|空|归|远|近|念|藏|野|息|隙|影|界|遇|微|留|初|旧|暖|凉|慢|轻|深|浅|明|暗|来|往|寻|望|听|触|等|行|止|开|合|散|聚|生|长|落|升|圆|缺|真|梦|柔|坚|新
""")

COLORS = split("""
鼠尾草绿:#A3B18A|陶土红:#B85C38|麦芽黄:#E9D8A6|暮色蓝:#457B9D|烟粉色:#D4A5A5|雾紫色:#6D6875|深海蓝:#264653|银杏黄:#E9C46A|
森林绿:#283618|阳光黄:#DDA15E|午夜蓝:#1D3557|石榴红:#E63946|米白色:#EAE4D9|炭黑色:#292929|海岸蓝:#4A8DB0|沙滩金:#E7CFA8|
苔藓绿:#667C5C|杏仁白:#F2E9D8|砖瓦红:#A44A3F|天空灰:#A8B6BF|橄榄绿:#808A51|琥珀色:#C8863C|黛青色:#41646B|贝壳粉:#EAC9C1|
雨云灰:#7B858B|桂花黄:#D9B44A|薄荷绿:#A6C9B2|葡萄紫:#755C78|乳白色:#F3EFE5|栗壳棕:#75543D|湖水绿:#5E9F94|蓝莓蓝:#445A8C|
落叶橙:#D28149|月光银:#C9D0D1|樱花粉:#E8B9C3|松针绿:#3D5A48|晨雾蓝:#A5C3CF|赤陶色:#C66D50|麦田金:#C6A052|山影灰:#6F7771|
海盐白:#F4F1E9|莓果红:#9F4055|孔雀蓝:#267D8A|亚麻色:#CDBD9F|竹叶绿:#729477|晚霞橘:#DE8D65|靛青色:#3D4C8A|砂岩米:#C9B59B|
薰衣草紫:#A99AC6|云母灰:#B5B2A9|铜锈绿:#5B8B7F|珊瑚粉:#E79C8C|泥土棕:#80634E|冰川蓝:#B7D8E4|柠檬黄:#E7D85B|墨绿色:#223C33|
燕麦白:#E6DCC7|胭脂红:#B44C63|青瓷绿:#91ADA4|深梅紫:#563C58|芦苇黄:#C8BD81|河石灰:#929A98|海棠红:#CF6A70|夜幕紫:#46425E|
青柠绿:#A9BE63|胡桃棕:#5E473A|水洗蓝:#7398AC|杏花白:#F6E7E0|烟草金:#A47C4B|松露灰:#77736C|薄暮粉:#C5A1A4|深湖绿:#295C57|
霜叶红:#B65B50|蜜桃橙:#E8A478|雨后青:#6F9E9A|沙丘黄:#DBC28F|蓝灰色:#748A9B|紫藤色:#9D87AC|石墨色:#4F5556|春草绿:#8FAD72
""")

COLOR_PAIRS = split("""
森林与阳光|冷色与暖色|黑与白|海岸与沙滩|苔藓与砖瓦|琥珀与黛青|贝壳与雨云|桂花与薄荷|葡萄与乳白|栗壳与湖水|
蓝莓与落叶|月光与樱花|松针与晨雾|赤陶与麦田|山影与海盐|莓果与孔雀|亚麻与竹叶|晚霞与靛青|砂岩与薰衣草|云母与铜锈|
珊瑚与泥土|冰川与柠檬|墨绿与燕麦|胭脂与青瓷|深梅与芦苇|河石与海棠|夜幕与青柠|胡桃与水洗蓝|杏花与烟草|松露与薄暮|
深湖与霜叶|蜜桃与雨后青|沙丘与蓝灰|紫藤与石墨|春草与陶土|暮蓝与银杏|雾紫与杏仁|天空与橄榄|烟粉与森林|深海与麦芽
""")

GEOMETRY = split("""
圆形|三角形|正方形|长方形|平行线|交错的线|对称轴|重复的形状|螺旋|自由曲线|
对角线|放射线|框中框|留白|三等分|弧线|折线|同心圆|波纹|网格|
重叠|斜面|垂直|水平|不完整的圆|黄金分割|向心|一条边界|阶梯形|两点之间
""")

LIGHT = split("""
逆光|微光|倒影|透光|剪影|斑驳|蓝调时刻|明暗交界|窗边的光|雨后的反光|
一束侧光|黄昏余晖|日出前的亮度|路灯下|阴影的边|树叶漏下的光|水面闪烁|玻璃上的亮点|晨光的方向|云缝间的光|
光的回声|暗处的细节|背光的轮廓|冷光与暖光|灯熄之前|地上的光斑|墙上的日影|夜里的孤光|雾中的亮处|月下的形状
""")

EMOTION = split("""
孤独|温暖|松弛|等待|希望|释然|疏离|遗憾|心动|怀念|
安心|迟疑|好奇|勇气|羞怯|欢喜|失落|平静|惊喜|眷恋|
惦念|不舍|轻盈|坚定|宁静|雀跃|寂静|宽慰|迷惘|渴望|
自由|克制|柔软|倔强|疲惫|清醒|怀旧|期待|无畏|脆弱|
从容|怅然|感激|亲近|陌生|满足|犹豫|坦然|敏感|怜惜
""")

TEXTURE = split("""
粗糙|光滑|褶皱|透明|锈蚀|柔软的边缘|颗粒|磨损|湿润|干燥|
起伏|裂纹|绒面|冰冷|温热|斑点|孔洞|纤维|剥落|磨砂|
反光|哑光|层叠|松散|紧密|剥落的色层|潮湿|粉末|皮革|木纹|
石纹|水痕|纸褶|金属光泽|细密|蓬松|坚硬|轻薄|沉重|有棱有角
""")

SYMBOL = split("""
0|1|2|3|4|5|6|7|8|9|∞|＋|－|＝|？|！|＆|％|＃|……
""")

PERSPECTIVE = split("""
身后的世界|一臂之内|仰望|低处的风景|从缝隙看世界|被遮挡的一部分|熟悉事物的陌生角度|从门里向外|从窗外向里|站在阶梯上|
贴近地面|退后三步|向左看|向右看|背对阳光|穿过玻璃|沿着墙走|从影子出发|从桥下看|从高处俯视|
靠近一片叶子|与孩子一样高|越过肩膀|透过水面|镜中的反方向|从角落出发|寻找第二层空间|只看边缘|转身之后|让远方靠近
""")

CONSTRAINT = split("""
不许拍天空|只拍影子|画面中不能有人|只拍一种颜色|不拍完整的事物|让主体远离画面中心|只拍自己身后的世界|只拍一条线|画面里保留空白|只看脚下|
不要使用正面角度|让画面只有一个亮点|不拍熟悉的入口|只拍反射|让主要物体保持很小|只拍圆形|只拍一件旧物|画面里不能有文字|只拍光落下的地方|避开最显眼的颜色|
只拍手可触及的地方|不让地平线居中|只拍被遮挡的部分|寻找三处重复|不拍完整的人脸|只拍自然形成的图案|让边框进入画面|只用逆光构图|只拍雨留下的痕迹|让影子比主体更重要|
只拍窗外|只拍窗内|选择一个低角度|让前景占一半|让背景讲故事|只拍安静的角落|不拍正在移动的主体|拍下即将消失的光|只拍一种质地|让两种距离同时出现|
只拍路上的标记|只拍水与岸相遇处|寻找一处不对称|只拍白色以外的亮色|让主体靠近边缘|只拍一扇门|不把天空放进画面|只拍没有被注意的细节|选择一处安全的高处视角|只用一个形状构图
""")

CONTRAST = split("""
新与旧|冷与热|远与近|动与静|自然与人工|秩序与混乱|存在与缺席|明与暗|轻与重|快与慢|
高与低|大与小|直与弯|粗与细|软与硬|开放与封闭|聚与散|满与空|亮与哑|圆与方|
平整与破碎|熟悉与陌生|早与晚|室内与室外|城市与植物|玻璃与石头|水与火的颜色|洁净与斑驳|生长与衰老|停留与经过|
规整与自由|透明与遮挡|金属与木头|阴影与光斑|边缘与中心|水平与垂直|热闹与寂静|过去与现在|期待与抵达|连续与中断|
深处与表面|相似与差异|对称与偏移|靠近与远离|向上与向下|顺序与偶然|坚固与脆弱|自然曲线与人工直线|湿润与干燥|清晰与模糊|
繁密与稀疏|柔和与锋利|留下与离开|相遇与错过|遮蔽与显露|漂浮与沉下|重复与例外|完整与残缺|平凡与奇异|两种时间
""")

OBJECTS = split("""
一扇窗|一片叶子|一把椅子|一块石头|一封信|一棵树|一条小路|一杯水|一盏灯|一双鞋|
一张桌子|一只杯子|一把钥匙|一个门把手|一面镜子|一本旧书|一张纸|一支笔|一只钟表|一个花瓶|
一根树枝|一朵云|一滴雨|一片影子|一块砖|一段台阶|一张车票|一只碗|一枚纽扣|一条围巾|
一把伞|一个纸袋|一只篮子|一扇铁门|一块玻璃|一条长椅|一张地图|一只贝壳|一束花|一片草地|
一株野草|一根羽毛|一条河|一座桥|一面墙|一条栏杆|一盏路灯|一只手套|一枚硬币|一片落叶|
一串果实|一颗种子|一个花蕾|一截树根|一片苔藓|一朵蘑菇|一段篱笆|一座小亭|一处屋檐|一块地砖|
一个影框|一扇纱窗|一条晾衣绳|一只水壶|一副眼镜|一个信箱|一块路牌|一张海报|一条裂缝|一处水洼|
一颗露珠|一片羽叶|一根电线|一段铁轨|一个瓶盖|一只木箱|一把扫帚|一只纸船|一块手帕|一个果核|
一条树影|一只鸟巢|一株藤蔓|一朵野花|一块云影|一片沙地|一截木桩|一只陶罐|一面旗|一张餐巾|
一条窗帘|一颗鹅卵石|一段围墙|一只风铃|一把旧锁|一面招牌|一片瓦|一条小溪|一片树皮|一枚印记
""")

NARRATIVE = split("""
世界忘记了什么？|如果今天是一部电影？|什么值得被留下？|一张想寄给未来自己的照片|有什么正在悄悄改变？|如果照片可以发出声音？|谁曾在这里停留？|十年后你会记得什么？|今天最短的故事在哪里？|哪一处细节像一句告白？|
什么比昨天更明亮？|谁替这条路取了名字？|如果窗户会讲故事？|你想把什么留给明天？|此刻有什么正在开始？|一个人离开后留下什么？|哪一处平凡值得庆祝？|什么正在慢慢消失？|你会把这张照片寄给谁？|如果时间能停一秒？|
一件物品的前半生|街角可能发生过什么？|谁在等待下一班车？|这道光从哪里来？|哪一条路没有走完？|今天的秘密藏在哪里？|一扇门的另一边是什么？|什么让你想起小时候？|谁会发现这个角落？|如果雨能留下信？|
一场不需要观众的演出|什么事物还在坚持？|一处刚刚发生的变化|你愿意为谁停下脚步？|有没有一种颜色属于今天？|哪一块石头记得海？|什么让城市变得柔软？|如果影子比人更诚实？|一段尚未结束的旅程|谁会在这里重逢？|
有什么一直在路上？|如果今天只有一封信？|一件旧物的新用途|哪一刻像故事的结尾？|什么值得再次靠近？|你希望陌生人看见什么？|一处被误解的美|谁为这盏灯留到最后？|什么让你愿意等待？|如果风有自己的地图？|
今日最后一束光|一张给十年后的照片|拍下舍不得消失的事物|一件无法用语言描述的事物|下一次经过这里会怎样？|一段从未说出的道歉|什么陪你度过了今天？|如果树会记住路人？|哪一处空间像一个拥抱？|一个只属于此刻的答案|
有什么在替我们告别？|谁把春天带进了房间？|如果云有回家的路？|某人留下的一点温度|一条路的第一位行人|谁在夜里把窗打开？|什么被反复修补？|哪一种安静最难得？|一件被时间改变的礼物|如果今天是故事的序章？|
谁在这里度过了午后？|一处来不及命名的风景|什么让你想起远方？|如果可以保存一种气味？|哪一片影子属于昨天？|我们怎样知道季节变了？|一张没有人物的合影|有谁会把这里当作家？|什么时候你觉得被理解？|一场刚好错过的相遇|
最不起眼的主角|什么仍然没有答案？|哪一束光会先离开？|如果一张照片只能留下空白？|今天最慢的一分钟|一段藏在墙上的历史|谁为这棵树停过步？|什么让你突然转身？|一个不需要解释的瞬间|哪一处风景像一封回信？|
你想把今天放在哪里？|如果道路有自己的记忆？|什么正在重新长出来？|一处尚未结束的等待|谁会听见这片寂静？|如果生活有一条旁白？|下一场雨会带走什么？|什么让普通的一天不同？|一张照片里的未完成|此刻你想记住什么？
""")

GEOMETRY_KEYS = split("""
circle|triangle|square|rectangle|parallel|cross|mirror|repeat|spiral|curve|
diagonal|radial|frame|empty|thirds|arc|zigzag|rings|wave|grid|
overlap|diagonal|parallel|horizontal|openCircle|golden|radial|border|steps|points
""")

PAIR_COLOR_INDICES = [
    (8, 9), (10, 11), (13, 12), (14, 15), (16, 18), (21, 22), (23, 24), (25, 26),
    (27, 28), (29, 30), (31, 32), (33, 34), (35, 36), (37, 38), (39, 40), (41, 42),
    (43, 44), (45, 46), (47, 48), (49, 50), (51, 52), (53, 54), (55, 56), (57, 58),
    (59, 60), (61, 62), (63, 64), (65, 66), (67, 68), (69, 70), (71, 72), (73, 74),
    (75, 76), (77, 78), (79, 1), (3, 7), (5, 17), (19, 20), (4, 8), (6, 2),
]

OBJECT_ICONS = {
    "窗": "window.vertical.closed", "叶": "leaf", "椅": "chair", "石": "circle.hexagongrid",
    "信": "envelope", "树": "tree", "路": "road.lanes", "水": "drop", "灯": "lightbulb",
    "鞋": "shoe", "桌": "table.furniture", "杯": "cup.and.saucer", "钥匙": "key",
    "门": "door.left.hand.closed", "镜": "mirror.side.left", "书": "book.closed", "纸": "doc",
    "笔": "pencil", "钟": "clock", "花": "camera.macro", "云": "cloud", "雨": "cloud.rain",
    "影": "sun.max", "砖": "square.grid.3x3", "阶梯": "stairs", "车票": "ticket",
    "碗": "circle", "纽扣": "circle.dotted", "围巾": "scarf", "伞": "umbrella",
    "袋": "bag", "篮": "basket", "玻璃": "square", "长椅": "chair.lounge",
    "地图": "map", "贝壳": "shell", "草": "leaf", "羽": "feather", "河": "water.waves",
    "桥": "bridge", "墙": "square", "栏杆": "line.3.horizontal", "手套": "hand.raised",
    "硬币": "circle", "种子": "circle.fill", "苔藓": "leaf", "蘑菇": "camera.macro",
    "亭": "house", "屋檐": "house", "信箱": "mailbox", "海报": "rectangle.portrait",
    "裂缝": "line.diagonal", "露珠": "drop", "铁轨": "tram", "瓶盖": "circle",
    "木箱": "shippingbox", "扫帚": "broom", "鸟": "bird", "藤": "leaf",
    "瓦": "square.grid.2x2", "溪": "water.waves", "旗": "flag", "风铃": "bell",
}


def visual_for(kind, title, index):
    if kind == "color":
        name, color = COLORS[index].split(":", 1)
        return {"colors": [color], "colorNames": [name]}
    if kind == "colorPair":
        a, b = PAIR_COLOR_INDICES[index]
        return {"colors": [COLORS[a].split(":", 1)[1], COLORS[b].split(":", 1)[1]],
                "colorNames": title.split("与", 1)}
    if kind == "geometry":
        return {"geometry": GEOMETRY_KEYS[index]}
    if kind == "character" or kind == "symbol":
        return {"glyph": title}
    if kind == "light":
        styles = ["backlight", "glimmer", "reflection", "translucent", "silhouette", "dappled", "blueHour", "boundary"]
        return {"style": styles[index % len(styles)]}
    if kind == "emotion":
        return {"style": ["alone", "warm", "open", "waiting", "hope"][index % 5],
                "colors": [["#80929B", "#DCE3E3"], ["#DBC4A2", "#F4E6D1"],
                           ["#A7B9A1", "#E6ECE3"], ["#A4A4A2", "#E9E7E2"],
                           ["#8FA8A0", "#E3EACB"]][index % 5]}
    if kind == "texture":
        return {"style": ["grain", "lines", "folds", "dots", "waves"][index % 5]}
    if kind == "perspective":
        return {"style": ["up", "down", "left", "right", "frame", "distance"][index % 6]}
    if kind == "constraint":
        return {"style": "limit", "glyph": ["viewfinder", "camera", "line.diagonal"][index % 3]}
    if kind == "contrast":
        return {"style": "split"}
    if kind == "object":
        icon = next((symbol for word, symbol in OBJECT_ICONS.items() if word in title), "square.on.square")
        return {"object": icon}
    return {"style": "editorial"}


def build():
    source = {
        "poetry": POETRY, "character": CHARACTER,
        "color": [item.split(":", 1)[0] for item in COLORS],
        "colorPair": COLOR_PAIRS, "geometry": GEOMETRY, "light": LIGHT,
        "emotion": EMOTION, "texture": TEXTURE, "symbol": SYMBOL,
        "perspective": PERSPECTIVE, "constraint": CONSTRAINT,
        "narrative": NARRATIVE, "contrast": CONTRAST, "object": OBJECTS,
    }
    SOURCE.mkdir(parents=True, exist_ok=True)
    all_themes = []
    for kind, expected in COUNTS.items():
        titles = source[kind]
        if len(titles) != expected or len(set(titles)) != expected:
            raise ValueError(f"{kind}: expected {expected} unique titles, got {len(titles)}")
        themes = []
        for index, title in enumerate(titles):
            visual = visual_for(kind, title, index)
            hint = GUIDANCE[kind][index % len(GUIDANCE[kind])]
            special = kind == "narrative" and index in {1, 3, 50, 51, 52, 53}
            themes.append({
                "id": f"{kind}-{index + 1:03d}", "type": kind,
                "group": GROUPS.get(kind, kind), "title": title, "hint": hint,
                "visual": visual, "isSpecial": special, "contentVersion": 1,
            })
        (SOURCE / f"{kind}.json").write_text(json.dumps(themes, ensure_ascii=False, indent=2) + "\n")
        all_themes.extend(themes)

    walk_themes = []
    for idx, (wid, subtype, desc, variant, direction, turns, dist_lvl, mins, target_sym) in enumerate(WALK_SPEC):
        visual = {
            "kind": "walkingRoute",
            "subtype": subtype,
            "variant": variant,
            "direction": direction,
            "visualSeed": abs(fnv1a_64_signed(wid)) % 1000000 + 1,
        }
        if turns is not None:
            visual["turnCount"] = turns
        if dist_lvl is not None:
            visual["distanceLevel"] = dist_lvl
        if mins is not None:
            visual["durationMinutes"] = mins
        if target_sym is not None:
            visual["targetSymbol"] = target_sym
        walk_themes.append({
            "id": wid,
            "type": "walk",
            "subtype": subtype,
            "group": "walk",
            "title": "偶然的散步",
            "englishTitle": "A LITTLE FURTHER",
            "hint": desc,
            "visual": visual,
            "isSpecial": False,
            "contentVersion": 1,
        })
    if len(walk_themes) != 100 or len({t["hint"] for t in walk_themes}) != 100:
        raise ValueError("walk must contain 100 unique descriptions")
    (SOURCE / "walk.json").write_text(json.dumps(walk_themes, ensure_ascii=False, indent=2) + "\n")
    all_themes.extend(walk_themes)

    if len(all_themes) != 980 or len({theme["id"] for theme in all_themes}) != 980:
        raise ValueError("catalog must contain 980 unique stable IDs")
    non_walk = [t for t in all_themes if t["type"] != "walk"]
    if len({theme["title"] for theme in non_walk}) != 880:
        raise ValueError("non-walk catalog must contain 880 distinct titles")
    specials = [theme for theme in all_themes if theme["isSpecial"]]
    if len(specials) != 6:
        raise ValueError("special collection must contain six themes")
    (SOURCE / "special.json").write_text(json.dumps(specials, ensure_ascii=False, indent=2) + "\n")
    BUNDLE.write_text(json.dumps(all_themes, ensure_ascii=False, separators=(",", ":")) + "\n")
    print("Built 980 themes across 15 categories (including 100 walk instructions)")


if __name__ == "__main__":
    build()
