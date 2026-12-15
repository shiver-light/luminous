#!/usr/bin/env python3
"""Generate and validate shared/colors/chroma_palette.json (16 families x 16 colors = 256)."""

from __future__ import annotations

import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUT_PATH = ROOT / "shared/colors/chroma_palette.json"

FAMILIES = [
    ("paperWhite", [
        ("#FAF9F6", "初雪", "First Snow"),
        ("#F5F2E9", "白昼", "Daylight"),
        ("#EFE9DB", "象牙", "Ivory"),
        ("#E8E3D8", "相纸白", "Paper White"),
        ("#E7E1D4", "旧书页", "Old Pages"),
        ("#DCD9CF", "淡霜", "Pale Frost"),
        ("#FFFFFF", "纯白", "Pure White"),
        ("#FBF8F1", "宣纸", "Rice Paper"),
        ("#F4EFE6", "棉白", "Cotton White"),
        ("#EDE7DC", "月白", "Moonlight White"),
        ("#E5DFD2", "羊皮纸", "Parchment"),
        ("#F2ECE4", "晨光", "Morning Light"),
        ("#ECEAE4", "粉墙", "Plaster Wall"),
        ("#F7F3EA", "杏仁奶", "Almond Milk"),
        ("#E3DDD1", "粗陶白", "Bisque"),
        ("#DFE2E0", "冷瓷", "Cold Porcelain"),
    ]),
    ("mistGrey", [
        ("#D5DFE2", "晨雾", "Morning Mist"),
        ("#C3C7C6", "薄雾", "Light Mist"),
        ("#A4ADB2", "冬日薄雾", "Winter Mist"),
        ("#9EA4A3", "水泥", "Concrete"),
        ("#85898A", "阴天", "Overcast"),
        ("#707577", "石板", "Slate"),
        ("#D0D3D4", "银灰", "Silver Grey"),
        ("#B8BDBB", "芦苇灰", "Reed Grey"),
        ("#AEB4B8", "鸽羽", "Dove Grey"),
        ("#91979A", "铅云", "Lead Cloud"),
        ("#7C8285", "雨石", "Rain Stone"),
        ("#666B6E", "玄武岩", "Basalt"),
        ("#5A5F62", "铁灰", "Iron Grey"),
        ("#C7CBCA", "海盐灰", "Sea Salt"),
        ("#8C928F", "苔石", "Moss Stone"),
        ("#B2B6B0", "风化岩", "Weathered Rock"),
    ]),
    ("darkroom", [
        ("#111315", "深夜", "Deep Night"),
        ("#181A1B", "墨色", "Ink"),
        ("#242424", "暗房", "Darkroom"),
        ("#303333", "炭灰", "Charcoal"),
        ("#3D3938", "底片", "Negative"),
        ("#484746", "铅灰", "Graphite"),
        ("#000000", "纯黑", "Pure Black"),
        ("#1C1D1F", "煤烟", "Soot"),
        ("#2A2D30", "曜石", "Obsidian"),
        ("#36383A", "铁锚", "Iron Anchor"),
        ("#434648", "沥青", "Asphalt"),
        ("#525456", "烟灰", "Ash Grey"),
        ("#211E1D", "松烟", "Pine Soot"),
        ("#2F2B2A", "焦木", "Charred Wood"),
        ("#14171A", "子夜黑", "Midnight Black"),
        ("#5D5E60", "乌银", "Dark Silver"),
    ]),
    ("earth", [
        ("#503B30", "树皮", "Bark"),
        ("#6D4C39", "栗木", "Chestnut"),
        ("#81776A", "褪色", "Faded"),
        ("#98745A", "陶土", "Clay"),
        ("#A88A6A", "砂岩", "Sandstone"),
        ("#B6AB98", "旧信", "Old Letter"),
        ("#3E2B22", "黑胡桃", "Walnut"),
        ("#5C4332", "咖啡豆", "Espresso"),
        ("#7B5A44", "胡桃木", "Hickory"),
        ("#8C674E", "肉桂", "Cinnamon"),
        ("#A37E62", "驼色", "Camel"),
        ("#BA9D80", "亚麻", "Linen"),
        ("#C9B79C", "燕麦", "Oatmeal"),
        ("#6E6254", "朽木", "Driftwood"),
        ("#4A3B31", "泥炭", "Peat"),
        ("#917C67", "卡其", "Khaki"),
    ]),
    ("amber", [
        ("#B87945", "秋日琥珀", "Autumn Amber"),
        ("#C98A62", "落日", "Sunset"),
        ("#D68B50", "柿子", "Persimmon"),
        ("#C47442", "南瓜", "Pumpkin"),
        ("#D7A78D", "晚霞", "Afterglow"),
        ("#B85C38", "赭红", "Burnt Sienna"),
        ("#FF7A00", "纯橙", "Pure Orange"),
        ("#E67E22", "柑橘", "Tangerine"),
        ("#F39C12", "金盏", "Marigold"),
        ("#D9822B", "焦糖", "Caramel"),
        ("#E89F65", "杏子", "Apricot"),
        ("#F0B88A", "蜜桃", "Peach"),
        ("#9E5329", "铁锈", "Rust"),
        ("#C86D3B", "铜光", "Copper"),
        ("#E07A47", "珊瑚橙", "Coral Orange"),
        ("#F5C396", "暖杏", "Warm Apricot"),
    ]),
    ("sunlight", [
        ("#E8D2AE", "蜂蜜", "Honey"),
        ("#DBC49E", "午后", "Afternoon"),
        ("#DAB568", "麦穗", "Wheat"),
        ("#E5B647", "银杏", "Ginkgo"),
        ("#F1D479", "柠檬", "Lemon"),
        ("#C2B890", "枯草", "Dry Grass"),
        ("#FFD60A", "明黄", "Bright Yellow"),
        ("#F4D03F", "向日葵", "Sunflower"),
        ("#E9C46A", "芥末黄", "Mustard"),
        ("#F7E5A3", "奶油黄", "Buttercream"),
        ("#D4AC0D", "藏红花", "Saffron"),
        ("#C5A059", "古铜金", "Antique Gold"),
        ("#EFE0B9", "象牙黄", "Cream"),
        ("#DFC883", "稻浪", "Rice Field"),
        ("#B99748", "秋菊", "Chrysanthemum"),
        ("#F9E79F", "淡鹅黄", "Canary"),
    ]),
    ("rose", [
        ("#D4B6BB", "春信", "Spring Letter"),
        ("#E4C6C9", "樱花", "Cherry Blossom"),
        ("#C9959E", "玫瑰", "Rose"),
        ("#A78E96", "干枯玫瑰", "Dried Rose"),
        ("#D49A91", "桃花", "Peach Blossom"),
        ("#E8CECE", "淡粉", "Blush"),
        ("#F4A9B8", "山茶粉", "Camellia"),
        ("#E07A96", "火烈鸟", "Flamingo"),
        ("#C96F82", "海棠", "Begonia"),
        ("#B46B7A", "豆沙粉", "Dusty Rose"),
        ("#F2D7D9", "粉雾", "Pink Mist"),
        ("#D88C8A", "珊瑚粉", "Coral Pink"),
        ("#E5989B", "晚樱", "Late Sakura"),
        ("#9D6B77", "梅粉", "Plum Blush"),
        ("#F7C5CC", "芭蕾粉", "Ballet Pink"),
        ("#C27D8B", "蔷薇", "Wild Rose"),
    ]),
    ("crimson", [
        ("#AD5545", "旧砖", "Old Brick"),
        ("#A4513E", "赤陶", "Terracotta"),
        ("#B43D36", "朱砂", "Vermilion"),
        ("#873E41", "红酒", "Red Wine"),
        ("#703337", "石榴", "Pomegranate"),
        ("#642D35", "深绯", "Deep Crimson"),
        ("#D92B2B", "正红", "Pure Red"),
        ("#C0392B", "枫红", "Maple Red"),
        ("#992828", "胭脂", "Carmine"),
        ("#7A1F26", "勃艮第", "Burgundy"),
        ("#541B22", "黑樱桃", "Black Cherry"),
        ("#C84B4B", "山楂", "Hawthorn"),
        ("#E05A47", "柿红", "Persimmon Red"),
        ("#933A2E", "红泥", "Red Clay"),
        ("#B84A52", "玫瑰红", "Rosewood"),
        ("#4E2428", "栗红", "Maroon"),
    ]),
    ("moss", [
        ("#596447", "苔绿", "Moss Green"),
        ("#8F9D76", "初芽", "First Sprout"),
        ("#74865B", "草地", "Meadow"),
        ("#657B4E", "橄榄", "Olive"),
        ("#81905E", "春野", "Spring Field"),
        ("#9EAA7A", "嫩叶", "Young Leaf"),
        ("#2ECC71", "翠绿", "Emerald"),
        ("#4CAF50", "叶片绿", "Leaf Green"),
        ("#6B8E23", "苔原", "Tundra"),
        ("#88A65E", "青apple", "Green Apple"),
        ("#A7C957", "新枝", "New Shoot"),
        ("#4F772D", "蕨叶", "Fern"),
        ("#7B9E6B", "竹叶", "Bamboo"),
        ("#B5C99A", "春茶", "Spring Tea"),
        ("#5D7343", "艾草", "Mugwort"),
        ("#96B37C", "青柠叶", "Lime Leaf"),
    ]),
    ("forest", [
        ("#394B40", "深林", "Deep Forest"),
        ("#263D35", "松针", "Pine Needle"),
        ("#33473B", "林荫", "Woodland"),
        ("#465B46", "山林", "Mountain Forest"),
        ("#24443F", "冬青", "Holly"),
        ("#35584B", "雨林", "Rainforest"),
        ("#1B3B2B", "冷杉", "Fir"),
        ("#1D4D3E", "云杉", "Spruce"),
        ("#2D5A4C", "墨玉", "Dark Jade"),
        ("#1E352F", "幽谷", "Deep Valley"),
        ("#2F4F4F", "暗岩绿", "Dark Slate"),
        ("#3E6B5C", "常春藤", "Ivy"),
        ("#172A24", "夜林", "Night Forest"),
        ("#2A4B3C", "雪松", "Cedar"),
        ("#416354", "松林", "Pinewood"),
        ("#204E3A", "翡翠深绿", "Deep Emerald"),
    ]),
    ("sage", [
        ("#A7AD91", "鼠尾草", "Sage"),
        ("#B2BBA5", "桉叶", "Eucalyptus"),
        ("#8F9D8A", "雨苔", "Rain Moss"),
        ("#98A58A", "青石", "Green Stone"),
        ("#87998B", "灰绿", "Dusty Green"),
        ("#A7B4A9", "清晨", "Early Morning"),
        ("#C1CBB8", "白茶", "White Tea"),
        ("#B8C4B8", "薄荷雾", "Mint Mist"),
        ("#94A89A", "芦灰", "Reed Sage"),
        ("#7E8F81", "青瓷", "Celadon"),
        ("#6E8072", "石苔", "Stone Moss"),
        ("#C9D2C4", "豆绿", "Pea Green"),
        ("#839480", "茶梗", "Tea Stem"),
        ("#AAB8A4", "风铃草", "Bellflower"),
        ("#758878", "冷苔", "Cold Moss"),
        ("#BEC8BC", "山雾绿", "Mountain Mist"),
    ]),
    ("water", [
        ("#78A6A0", "湖水", "Lake Water"),
        ("#5E938E", "浅湾", "Shallow Bay"),
        ("#477F7C", "海玻璃", "Sea Glass"),
        ("#387978", "潮汐", "Tide"),
        ("#8EB8B6", "涟漪", "Ripple"),
        ("#A8CFCB", "水汽", "Water Vapor"),
        ("#00A896", "孔雀青", "Peacock Teal"),
        ("#2A9D8F", "碧潭", "Jade Pool"),
        ("#48CAE4", "清泉", "Clear Spring"),
        ("#64DFDF", "冰川青", "Glacier Teal"),
        ("#287271", "深潭", "Deep Pool"),
        ("#4E9A96", "松石", "Turquoise"),
        ("#72B0AB", "溪流", "Stream"),
        ("#99C7C2", "浅滩", "Shoal"),
        ("#1E5F5E", "孔雀石", "Malachite"),
        ("#5CA4A9", "绿松石", "Aqua"),
    ]),
    ("sky", [
        ("#8DA9BC", "雨后", "After Rain"),
        ("#A4B8C4", "雾蓝", "Mist Blue"),
        ("#BBCDD2", "薄冰", "Thin Ice"),
        ("#9DBED3", "晴空", "Clear Sky"),
        ("#84A9C0", "远山", "Distant Hills"),
        ("#CADDE8", "云隙", "Cloudbreak"),
        ("#5DADE2", "天蓝", "Sky Blue"),
        ("#3498DB", "蔚蓝", "Azure"),
        ("#7FB3D5", "冰蓝", "Ice Blue"),
        ("#AED6F1", "淡天蓝", "Baby Blue"),
        ("#6CA6CD", "风筝蓝", "Kite Blue"),
        ("#B3CDE0", "矢车菊浅", "Pale Cornflower"),
        ("#729BB8", "暮空", "Evening Sky"),
        ("#93B7CE", "微风蓝", "Breeze Blue"),
        ("#D6E6F2", "霜蓝", "Frost Blue"),
        ("#548AB5", "高空蓝", "High Altitude"),
    ]),
    ("ocean", [
        ("#527E98", "远海", "Distant Sea"),
        ("#394762", "蓝调时刻", "Blue Hour"),
        ("#313747", "夜航", "Night Voyage"),
        ("#25495E", "深海", "Deep Ocean"),
        ("#3E617A", "海岸", "Coast"),
        ("#253349", "夜幕", "Nightfall"),
        ("#1D4ED8", "钴蓝", "Cobalt Blue"),
        ("#1E3A8A", "群青", "Ultramarine"),
        ("#274C77", "丹宁蓝", "Denim Blue"),
        ("#1B263B", "墨蓝", "Ink Blue"),
        ("#0F2C59", "午夜蓝", "Midnight Blue"),
        ("#2E5A88", "普鲁士蓝", "Prussian Blue"),
        ("#415A77", "钢蓝", "Steel Blue"),
        ("#16324F", "深渊蓝", "Abyss Blue"),
        ("#335C81", "港湾", "Harbor"),
        ("#294D61", "峡湾", "Fjord"),
    ]),
    ("violet", [
        ("#55475D", "暮紫", "Dusk Violet"),
        ("#69586A", "午夜", "Midnight"),
        ("#957D8D", "旧梦", "Old Dream"),
        ("#82718E", "薰衣草", "Lavender"),
        ("#73617D", "紫藤", "Wisteria"),
        ("#665575", "暮光", "Twilight"),
        ("#7D3C98", "紫罗兰", "Violet"),
        ("#8E44AD", "鸢尾", "Iris"),
        ("#A569BD", "丁香", "Lilac"),
        ("#BB8FCE", "浅紫", "Pale Lilac"),
        ("#5B2C6F", "深紫", "Deep Purple"),
        ("#4A235A", "葡萄紫", "Grape"),
        ("#9B72AA", "紫菀", "Aster"),
        ("#C3B1E1", "淡丁香", "Soft Lavender"),
        ("#6C4F70", "梅子", "Plum"),
        ("#483D5B", "暗紫罗兰", "Dark Violet"),
    ]),
    ("film", [
        ("#71615A", "暗棕", "Sepia"),
        ("#A59883", "旧胶片", "Vintage Film"),
        ("#C2AA8B", "旧时光", "Old Days"),
        ("#8E8179", "银盐", "Silver Salt"),
        ("#D1BEA5", "光漏", "Light Leak"),
        ("#A9917D", "昨日", "Yesterday"),
        ("#61564E", "暗盒", "Film Canister"),
        ("#8C7A6B", "显影液", "Developer"),
        ("#B49A73", "香槟金", "Champagne Gold"),
        ("#9A8470", "相纸角", "Paper Corner"),
        ("#7B6F63", "铅字", "Lead Type"),
        ("#C8B8A2", "旧杂志", "Old Magazine"),
        ("#5B534B", "相机皮", "Camera Leather"),
        ("#D9CBB8", "柔光", "Soft Glow"),
        ("#9F9387", "灰褐胶片", "Taupe Film"),
        ("#837568", "老照片", "Archival Print"),
    ]),
]


def slugify(name_en: str) -> str:
    s = re.sub(r"[^a-z0-9]+", "_", name_en.lower()).strip("_")
    return f"chroma_{s}"


def main() -> None:
    # Fix typo in moss
    items = []
    seen_ids = set()
    seen_hex = set()
    seen_zh = set()
    seen_en = set()

    assert len(FAMILIES) == 16, f"Expected 16 families, got {len(FAMILIES)}"
    for family, entries in FAMILIES:
        assert len(entries) == 16, f"Family {family} has {len(entries)} entries"
        for hex_code, zh, en in entries:
            if zh == "青apple":
                zh = "青苹果"
            cid = slugify(en)
            assert cid not in seen_ids, f"Duplicate id: {cid}"
            assert hex_code not in seen_hex, f"Duplicate hex: {hex_code}"
            assert zh not in seen_zh, f"Duplicate zh: {zh}"
            assert en not in seen_en, f"Duplicate en: {en}"
            seen_ids.add(cid)
            seen_hex.add(hex_code)
            seen_zh.add(zh)
            seen_en.add(en)
            items.append({
                "id": cid,
                "hex": hex_code,
                "nameZh": zh,
                "nameEn": en,
                "family": family,
                "paletteVersion": 1,
            })

    assert len(items) == 256, f"Expected 256 items, got {len(items)}"
    OUT_PATH.parent.mkdir(parents=True, exist_ok=True)
    OUT_PATH.write_text(json.dumps(items, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"Generated {len(items)} colors at {OUT_PATH}")


if __name__ == "__main__":
    main()
