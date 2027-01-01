from pathlib import Path
import runpy

enable = runpy.run_path(str(Path("scripts/apply-niri-config.py")))["enable_taps"]
for original in [
    "",
    "input { keyboard { numlock; }; }",
    'input { touchpad { off; natural-scroll; tap-button-map "left-middle-right"; }; }',
    """input {
    mouse { left-handed; }
    touchpad {
        // tap
        disabled-on-external-mouse
        tap
        accel-speed 0.25
        natural-scroll
    }
}
""",
]:
    updated = enable(original)
    assert enable(updated) == updated, updated
    assert updated.count('tap-button-map "left-right-middle"') == 1
    assert updated.count("\n        tap\n") == 1
    assert "disabled-on-external-mouse" not in updated and "off;" not in updated
    for key in ["numlock", "left-handed", "natural-scroll", "accel-speed 0.25"]:
        assert (key in original) == (key in updated)
