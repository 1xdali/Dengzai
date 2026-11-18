from math import atan2, cos, exp, hypot, sin
from pathlib import Path

from PIL import Image


WIDTH, HEIGHT = 480, 316


def gaussian(distance, width):
    return exp(-0.5 * (distance / width) ** 2)


def grain(column, row):
    value = ((column * 73856093) ^ (row * 19349663)) & 0xFFFFFFFF
    value = ((value ^ (value >> 16)) * 0x45D9F3B) & 0xFFFFFFFF
    return ((value ^ (value >> 16)) & 255) / 255


def sample(column, row):
    horizontal = (column + 0.5 - WIDTH / 2) / 79
    vertical = (HEIGHT / 2 - row - 0.5) / 79
    along = horizontal * 0.933 + vertical * 0.36
    across = vertical * 0.933 - horizontal * 0.36
    radius = hypot(horizontal, vertical * 1.03)
    angle = atan2(vertical, horizontal)
    grit = grain(column, row)

    rim = radius - (0.99 + 0.024 * sin(angle * 2 - 0.6))
    rim_light = 0.77 + 0.18 * sin(angle + 0.15) + 0.09 * cos(angle * 3)
    filaments = 0.13 * gaussian(rim - 0.103, 0.023) + 0.07 * gaussian(rim - 0.147, 0.027)
    lens = (0.78 * gaussian(rim, 0.051) + 0.36 * gaussian(rim - 0.024, 0.144) + filaments) * rim_light

    flow_center = 0.052 * sin(along * 2.4) + 0.018 * along
    delta = across - flow_center
    flow_width = 0.064 + 0.025 * min(abs(along), 2.6)
    fibers = 0.78 + 0.12 * sin(delta * 135 + sin(along * 3) * 2) + 0.07 * sin(delta * 265 - along * 11)
    flow_fade = exp(-(abs(along) / 2.23) ** 3.8)
    rim_knot = gaussian(abs(along) - 0.98, 0.30)
    disk = (0.54 + 0.39 * rim_knot + 0.08 * sin(along + 0.3)) * flow_fade
    disk *= fibers * gaussian(delta, flow_width) + 0.18 * gaussian(delta, flow_width * 2.8)
    disk *= 0.84 + 0.32 * grit

    haze = 0.085 * gaussian(radius - 1.03, 0.43) * (0.61 + 0.39 * max(0, sin(angle)))
    sky = (0.015 + 0.013 * gaussian(radius - 1.7, 0.67)) * (0.8 + 0.4 * grit)
    ring = lens * (0.92 + 0.16 * grit)
    return tuple(round(255 * (1 - exp(-channel))) for channel in (
        sky + 1.18 * haze + 2.13 * ring + 2.97 * disk,
        sky * 1.43 + 1.11 * haze + 1.89 * ring + 2.04 * disk,
        sky * 1.70 + 1.20 * haze + 1.60 * ring + 1.34 * disk,
    ))


if __name__ == "__main__":
    image = Image.new("RGB", (WIDTH, HEIGHT))
    image.putdata([sample(column, row) for row in range(HEIGHT) for column in range(WIDTH)])
    output = Path(__file__).resolve().parents[1] / "Resources" / "HissoryBlackHole.jpg"
    image.save(output, quality=91, optimize=True)
