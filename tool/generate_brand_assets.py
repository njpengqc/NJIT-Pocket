"""生成 NJIT Pocket 品牌图片资源（图标、启动图、商店图）。

用法：
    python tool/generate_brand_assets.py

依赖 Pillow；字体使用 Windows 自带 Arial Bold / 微软雅黑 Bold。
非 Windows 环境请把 FONT_* 改成任意可用字体路径。
"""

from __future__ import annotations

import os

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ASSETS = os.path.join(ROOT, "assets", "branding")
ANDROID_RES = os.path.join(ROOT, "android", "app", "src", "main", "res")
STORE = os.path.join(ROOT, "store")

FONT_BOLD = "C:/Windows/Fonts/arialbd.ttf"
FONT_CN_BOLD = "C:/Windows/Fonts/msyhbd.ttc"

NAVY = (11, 43, 87)
BLUE = (27, 95, 174)
WHITE = (255, 255, 255, 255)


def _font(size: int, path: str = FONT_BOLD) -> ImageFont.FreeTypeFont:
    return ImageFont.truetype(path, max(1, int(size)))


def _spaced_width(draw, text, fnt, tracking) -> float:
    return sum(draw.textlength(ch, font=fnt) for ch in text) + tracking * (len(text) - 1)


def _fit_font(draw, text, target_width, tracking_ratio, start=400):
    fnt = _font(start)
    width = _spaced_width(draw, text, fnt, start * tracking_ratio)
    size = int(start * target_width / width)
    fnt = _font(size)
    return fnt, size * tracking_ratio


def _draw_spaced(draw, text, center_x, center_y, fnt, tracking, fill):
    total = _spaced_width(draw, text, fnt, tracking)
    x = center_x - total / 2
    for char in text:
        draw.text((x, center_y), char, font=fnt, fill=fill, anchor="lm")
        x += draw.textlength(char, font=fnt) + tracking


def mark_image(size: int, color=WHITE, width_ratio: float = 0.76) -> Image.Image:
    """透明底、白色 NJIT / POCKET 字标。"""
    canvas = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    draw = ImageDraw.Draw(canvas)

    big_font, big_tracking = _fit_font(
        draw, "NJIT", size * width_ratio, tracking_ratio=0.02
    )
    small_font, small_tracking = _fit_font(
        draw, "POCKET", size * width_ratio * 0.52, tracking_ratio=0.26
    )

    _draw_spaced(draw, "NJIT", size / 2, size * 0.425, big_font, big_tracking, color)
    _draw_spaced(
        draw, "POCKET", size / 2, size * 0.615, small_font, small_tracking, color
    )
    return canvas


def _gradient(size: int) -> Image.Image:
    base = Image.new("RGBA", (size, size))
    draw = ImageDraw.Draw(base)
    for y in range(size):
        t = y / max(1, size - 1)
        color = tuple(
            int(NAVY[i] + (BLUE[i] - NAVY[i]) * t * 0.92) for i in range(3)
        )
        draw.line([(0, y), (size, y)], fill=color + (255,))
    return base


def _rounded(img: Image.Image, radius_ratio: float = 0.22) -> Image.Image:
    size = img.size[0]
    mask = Image.new("L", (size, size), 0)
    ImageDraw.Draw(mask).rounded_rectangle(
        [0, 0, size - 1, size - 1], radius=int(size * radius_ratio), fill=255
    )
    out = img.copy()
    out.putalpha(mask)
    return out


def app_icon(size: int = 1024, rounded: bool = True) -> Image.Image:
    icon = _gradient(size)
    icon.alpha_composite(mark_image(size, width_ratio=0.72))
    return _rounded(icon) if rounded else icon


def adaptive_foreground(size: int) -> Image.Image:
    canvas = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    mark_size = int(size * 0.60)
    mark = mark_image(mark_size, width_ratio=0.80)
    offset = ((size - mark_size) // 2, (size - mark_size) // 2)
    canvas.alpha_composite(mark, offset)
    return canvas


def splash_logo(size: int) -> Image.Image:
    return mark_image(size, width_ratio=0.86)


def feature_graphic(width: int = 1024, height: int = 500) -> Image.Image:
    base = Image.new("RGBA", (width, height))
    draw = ImageDraw.Draw(base)
    for x in range(width):
        t = x / max(1, width - 1)
        color = tuple(int(NAVY[i] + (BLUE[i] - NAVY[i]) * t) for i in range(3))
        draw.line([(x, 0), (x, height)], fill=color + (255,))

    mark = mark_image(360, width_ratio=0.74)
    base.alpha_composite(mark, (70, (height - 360) // 2))

    cn_font = _font(46, FONT_CN_BOLD)
    en_font = _font(22, FONT_CN_BOLD)
    draw.text((470, 172), "NJIT Pocket", font=_font(64), fill=WHITE, anchor="lm")
    draw.text((472, 240), "一站式校园入口", font=cn_font, fill=(255, 255, 255, 235), anchor="lm")
    draw.text(
        (472, 300),
        "信息门户 · 教务 · 校历 · 报修 · 一卡通",
        font=en_font,
        fill=(255, 255, 255, 190),
        anchor="lm",
    )
    return base


def _save(img: Image.Image, path: str) -> None:
    os.makedirs(os.path.dirname(path), exist_ok=True)
    img.save(path, optimize=True)
    print("wrote", os.path.relpath(path, ROOT))


def main() -> None:
    os.makedirs(ASSETS, exist_ok=True)
    os.makedirs(STORE, exist_ok=True)

    # App 内使用（首页头部）
    _save(mark_image(512, width_ratio=0.76), os.path.join(ASSETS, "mark_white.png"))

    # 商店素材
    _save(app_icon(1024), os.path.join(STORE, "app-icon-1024.png"))
    _save(feature_graphic(), os.path.join(STORE, "feature-graphic-1024x500.png"))

    # Android 传统图标
    launcher_sizes = {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}
    for density, px in launcher_sizes.items():
        icon = app_icon(px)
        _save(icon, os.path.join(ANDROID_RES, f"mipmap-{density}", "ic_launcher.png"))
        _save(icon, os.path.join(ANDROID_RES, f"mipmap-{density}", "ic_launcher_round.png"))

    # 自适应图标前景（108dp 画布）
    foreground_sizes = {
        "mdpi": 108,
        "hdpi": 162,
        "xhdpi": 216,
        "xxhdpi": 324,
        "xxxhdpi": 432,
    }
    for density, px in foreground_sizes.items():
        _save(
            adaptive_foreground(px),
            os.path.join(ANDROID_RES, f"mipmap-{density}", "ic_launcher_foreground.png"),
        )

    # 启动图字标
    splash_sizes = {"mdpi": 96, "hdpi": 144, "xhdpi": 192, "xxhdpi": 288, "xxxhdpi": 384}
    for density, px in splash_sizes.items():
        _save(
            splash_logo(px),
            os.path.join(ANDROID_RES, f"drawable-{density}", "splash_logo.png"),
        )


if __name__ == "__main__":
    main()
