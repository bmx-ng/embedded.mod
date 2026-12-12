"""Run the portable raster/UI and interactive conformance fixtures with the desktop BlitzMax runtime."""
from pathlib import Path
import shutil
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1]
modules = ("drivers.mod/display.mod/display", "drivers.mod/display.mod/font.mod/font",
           "drivers.mod/display.mod/image.mod/image", "graphics2d.mod/graphics2d", "ui.mod/ui",
           "graphics2d.mod/partial.mod/partial", "ui.mod/partial.mod/partial", "ui.mod/rotation.mod/rotation",
           "drivers.mod/touch.mod/touch", "ui.mod/controls.mod/controls", "ui.mod/interactive.mod/interactive",
           "drivers.mod/display.mod/fonts.mod/spleen.mod/size5x8.mod/size5x8",
           "ui.mod/cache.mod/cache", "ui.mod/icons.mod/icons", "ui.mod/dashboard.mod/dashboard", "ui.mod/entry.mod/entry",
           "graphics2d.mod/sprite.mod/sprite", "graphics2d.mod/commands.mod/commands")
# A temporary namespace enables just the portable modules on desktop. The actual
# BRL runtime and standard I/O must retain their normal desktop build conditions.
with tempfile.TemporaryDirectory(prefix="rendertest", suffix=".mod", dir=root.parent) as namespace, \
        tempfile.TemporaryDirectory() as work:
    destination = Path(namespace)
    prefix = destination.stem
    for module in modules:
        source = root / (module + ".bmx")
        target = destination / source.relative_to(root)
        target.parent.mkdir(parents=True, exist_ok=True)
        code = source.read_text().replace("Module Embedded.", f"Module {prefix}.")
        code = code.replace("Import Embedded.", f"Import {prefix}.").replace("\n?embedded\n", "\n?\n")
        target.write_text(code)
        for asset in source.parent.glob("*.ebf"):
            shutil.copy2(asset, target.parent)
        if (source.parent / "native").exists():
            shutil.copytree(source.parent / "native", target.parent / "native")

    cache_test = Path(work) / "ui_cache_host"
    subprocess.run(["cc", "-std=c11", "-Wall", "-Wextra", "-Werror",
                    root / "tests/ui_cache_host.c", "-o", cache_test], check=True)
    subprocess.run([cache_test], check=True)

    packet_test = Path(work) / "sharpmemory_dma_rows"
    subprocess.run(["cc", "-std=c11", "-Wall", "-Wextra", "-Werror",
                    root / "tests/sharpmemory_dma_rows.c", "-o", packet_test], check=True)
    subprocess.run([packet_test], check=True)

    for source in ("tests/ui_cache.bmx", "tests/embedded_partial_equivalence.bmx", "tests/embedded_ui_conformance.bmx",
                   "benchmarks/graphics2d/retained_gauge.bmx",
                   "tests/touch_spinbox.bmx", "tests/touch_roller.bmx", "tests/stepper_entry.bmx", "tests/dashboard_widgets.bmx", "tests/sharpmemory_wire_host.bmx", "tests/embedded_coverage_font.bmx"):
        fixture = Path(work) / Path(source).name
        code = (root / source).read_text()
        if "' DRIVER_TYPES" in code:
            driver = (root / "drivers.mod/displays.mod/sharpmemory.mod/sharpmemory.bmx").read_text()
            types = driver[driver.index("Type TSharpMemoryConfig"):].removesuffix("?\n")
            code = code.replace("' DRIVER_TYPES", types.replace("\n?embedded\n", "\n?\n"))
        fixture.write_text(code.replace("Import Embedded.", f"Import {prefix}."))
        executable = fixture.with_suffix("")
        subprocess.run([root.parents[1] / "bin/bmk", "makeapp", "-r", "-o", executable, fixture], check=True)
        subprocess.run([executable], check=True)
