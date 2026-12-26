"""Draw known pages, send their views to tools/dev stitch and measure the returned PNGs."""
import argparse
import json
import shutil
import subprocess
import tempfile
import time
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFont

kinds = ("plain header footer rails sidebar rightbar lazy repeated numbered identical blank gap caret animation "
         "smooth uneven bounce upward fractional snapped dark narrow wide combined long").split()


def page(kind, scale):
    w = {"narrow": 51, "wide": 3072, "long": 720}.get(kind, 480)
    h = 900 if kind == "long" else 420
    top = 54 if kind in ("header", "rails", "combined") else 0
    foot = 37 if kind in ("footer", "rails", "combined") else 0
    side = 142 if kind in ("sidebar", "rightbar", "combined") else 0
    body = h - top - foot
    offsets = [i * 157 for i in range(8)]
    if kind == "long":
        offsets = list(range(0, 60000-h, 550)) + [60000-h]
    if kind == "smooth":
        offsets = [0, 71, 143, 221, 292, 293, 369, 461, 578, 599, 723]
    if kind in ("fractional", "snapped"):
        offsets = [0, 73.5, 143, 233.5, 307, 397.5, 511, 599.5, 723]
    if kind in ("uneven", "combined", "upward"):
        offsets = [0, 1, 37, 243, 323, 516, 693, 714, 903]
    if kind == "upward":
        offsets.reverse()
    if kind == "bounce":
        offsets += [1086, 1045, 1099, 1099]
    if kind in ("numbered", "identical"):
        offsets = [i * 150 for i in range(8)]
    length = body + max(offsets)
    dark = kind in ("dark", "combined")
    paper, ink, muted = ("#16171b", "#eff3f7", "#91969f") if dark else ("#ffffff", "#1d2730", "#697484")
    font = ImageFont.load_default(14 * scale)
    small = ImageFont.load_default(11 * scale)
    image = Image.new("RGB", (w*scale, length*scale), paper)
    draw = ImageDraw.Draw(image)
    for i, y in enumerate(range(0, length, 50)):
        row = 3 if kind in ("repeated", "identical", "numbered") else i
        x = (side+7)*scale
        y *= scale
        c = (18 + row*37 % 187, 80 + row*17 % 169, 110 + row*7 % 140)
        draw.rounded_rectangle((x, y+6*scale, x+32*scale, y+38*scale), radius=5*scale, fill=c)
        draw.text((x+42*scale, y+6*scale), f"Field notes   /   {row:04d}", ink, font)
        draw.text((x+42*scale, y+24*scale), "North ridge   " + "•" * (row % 9+1), muted, small)
        if kind == "numbered":
            draw.text(((w-51)*scale, y+14*scale), f"{i:04d}", ink, small)
        draw.line((x, y+46*scale, (w-9)*scale, y+46*scale), muted)
    if kind in ("blank", "gap"):
        image.paste(paper, (0, 371*scale, w*scale, (568 if kind == "blank" else 926)*scale))
    if kind == "lazy":
        draw.rectangle((72*scale, 204*scale, 417*scale, 365*scale), "#c6e4fc")
        for n in range(9):
            draw.ellipse(((84+30*n)*scale, (236+9*n)*scale, (164+30*n)*scale, (315+5*n)*scale), (32, 123+n*11, 128))
    if side:
        draw.rectangle((0, 0, side*scale-1, length*scale-1), "#29323e")
        for i in range(8):
            draw.text((12*scale, (9+32*i)*scale), f"Section  {i+1}", "#f2f5fc", font)
    truth = Image.new("RGB", (w*scale, (length+top+foot)*scale), "#132e40")
    truth.paste(image, (0, top*scale))
    draw = ImageDraw.Draw(truth)
    if top:
        draw.text((16*scale, 16*scale), "Notebook   /   Field notes", "white", font)
    if foot:
        draw.text((16*scale, (top+length+9)*scale), "Saved locally", "white", font)
    if kind == "rightbar":
        truth = ImageChops.offset(truth, -side*scale, 0)
    mask = Image.new("L", truth.size, 0)
    for index, pos in enumerate(offsets):
        y = int(pos * scale)
        frame = truth.crop((0, 0, w*scale, h*scale))
        view = image.crop((0, y, w*scale, y+body*scale))
        if kind == "fractional" and pos*scale != y:
            view = Image.blend(view, image.crop((0, y+1, w*scale, y+body*scale+1)), .5)
        if side:
            view.paste(image.crop((0, 0, side*scale, body*scale)), (0, 0))
        if kind == "lazy" and index == 0:
            view.paste("#e7e7e7", (72*scale, 204*scale, 418*scale, 366*scale))
        if kind in ("caret", "animation", "combined"):
            a, b = (1, 18) if kind == "caret" else (26, 24)
            x = (w-48)*scale
            r = (x, 176*scale, x+a*scale, (176+b)*scale)
            if kind != "caret" or index % 2 == 0:
                view.paste(("#ec9465", "#0e819f")[index%2], r)
                mask.paste(255, tuple(v+(top*scale+y if k%2 else 0) for k, v in enumerate(r)))
        if kind == "rightbar":
            view = ImageChops.offset(view, -side*scale, 0)
        frame.paste(view, (0, top*scale))
        if foot:
            frame.paste(truth.crop((0, truth.height-foot*scale, truth.width, truth.height)), (0, (h-foot)*scale))
        yield frame
    yield truth, mask, [int(y*scale)-offsets[0]*scale for y in offsets]


def compare(truth, result, mask, folder):
    common = (0, 0, min(truth.width, result.width), min(truth.height, result.height))
    if truth.size == result.size:
        diff = ImageChops.difference(truth, result)
    else:
        diff = ImageChops.difference(truth.crop(common), result.crop(common))
    changed = diff.convert("L", (1, 1, 1, 0))
    if truth.size != result.size:
        extent = Image.new("L", (max(truth.width, result.width), max(truth.height, result.height)))
        extent.paste(255, (0, 0, *truth.size))
        extent.paste(255, (0, 0, *result.size))
        extent.paste(changed, common)
        changed = extent
    changed.paste(0, (0, 0, *truth.size), mask)
    wrong = changed.width*changed.height - changed.histogram()[0]
    if wrong:
        changed.save(folder / "difference.png")
        return dict(wrong=wrong, bounds=changed.getbbox())
    return dict(wrong=0)


def measure(kind, scale, folder, pid):
    paths = []
    for view in page(kind, scale):
        if isinstance(view, tuple):
            truth, mask, offsets = view
            break
        paths.append(folder / f"{len(paths):03}.png")
        view.save(paths[-1], compress_level=1)
    truth.save(folder / "page.png", compress_level=1)
    out = folder / "result.png"
    start = time.monotonic()
    command = ["tools/dev", "stitch", *paths, "--out", out, "--json"]
    with subprocess.Popen(command, stdout=subprocess.PIPE) as job:
        peak = 0
        while True:
            try:
                reply = json.loads(job.communicate(timeout=.02 if kind == "long" else 120)[0])
                break
            except subprocess.TimeoutExpired:
                if time.monotonic() - start > 120:
                    job.kill()
                    raise
                peak = max(peak, int(subprocess.check_output(["ps", "-o", "rss=", "-p", str(pid)])))
    report = dict(kind=kind, scale=scale, frames=len(paths), size=truth.size, seconds=round(time.monotonic()-start, 3))
    if peak:
        report["rss_MiB"] = round(peak/1024, 1)
    if "code" in reply:
        report.update(code=reply["code"], reason=reply["error"], pairs=reply.get("failed_pairs", []))
    else:
        result = Image.open(out).convert("RGB")
        plan = reply["stitch"]
        report.update(actual=result.size, estimated=plan["ambiguous"])
        if plan["offsets"] != offsets:
            report["offsets"] = plan["offsets"]
        if "skipped" in plan.get("frame_states", []):
            report["skipped"] = [i for i, state in enumerate(plan["frame_states"], 1) if state == "skipped"]
        report.update(compare(truth, result, mask, folder))
    print(json.dumps(report), flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("work", type=Path)
    parser.add_argument("kinds", nargs="*")
    parser.add_argument("--keep", action="store_true")
    args = parser.parse_args()
    status = json.loads(subprocess.check_output(["tools/dev", "status", "--json"]))
    if not status.get("dev") or not args.work.name.endswith(".noindex"):
        parser.error("Use a development resident and a work folder ending in .noindex.")
    args.work.mkdir(exist_ok=True, parents=True)
    for kind in args.kinds or kinds:
        if kind not in kinds:
            parser.error(f"Unknown page {kind}")
        for scale in ([1] if kind == "long" else [1, 2]):
            folder = Path(tempfile.mkdtemp(prefix=f"{kind}-{scale}x-", dir=args.work.resolve()))
            try:
                measure(kind, scale, folder, status["pid"])
            finally:
                if not args.keep:
                    shutil.rmtree(folder)


if __name__ == "__main__":
    main()
