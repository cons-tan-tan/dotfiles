import pathlib
import sys

source, standard, fine, codex, artifacts = map(pathlib.Path, sys.argv[1:])
base = (standard / "SKILL.md").read_text()
assert base == (source / "SKILL.md").read_text(), "standard skill changed"

# Staging and publication must agree across all clients. Codex gets its
# grouping policy from SessionStart, so its skill must stay neutral.
for profile in (fine, codex):
    variant = (profile / "SKILL.md").read_text()
    assert "\nname: commit\n" in variant
    assert base.split("## Arguments", 1)[1].split("\n2. ", 1)[0] == variant.split(
        "## Arguments", 1
    )[1].split("\n2. ", 1)[0]
    assert base.split("\n3. ", 1)[1] == variant.split("\n3. ", 1)[1]
    assert "independently revertible" not in variant
    assert "include both sides and update references" not in variant
    assert "Creates atomic" not in variant
    assert len(variant.splitlines()) < 150
    assert (standard / "SKILL.md.license").read_bytes() == (
        profile / "SKILL.md.license"
    ).read_bytes()

assert "prefer more commits" in (fine / "SKILL.md").read_text()
assert "prefer more commits" not in (codex / "SKILL.md").read_text()
for profile, chosen in (("standard", standard), ("fine-grained", fine)):
    assert (artifacts / profile / ".claude/skills/commit").resolve() == chosen
