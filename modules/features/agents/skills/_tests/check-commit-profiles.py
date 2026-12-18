import pathlib
import sys


def shared_sections(text):
    arguments = text.split("## Arguments", 1)[1].split("\n2. ", 1)[0]
    remaining_steps = text.split("\n3. ", 1)[1]
    return arguments, remaining_steps


source, standard, fine, codex, artifacts = map(pathlib.Path, sys.argv[1:])
base = (standard / "SKILL.md").read_text()
assert base == (source / "SKILL.md").read_text(), "standard skill changed"

# Staging and publication must agree across all clients. Codex gets its
# grouping policy from SessionStart, so its skill must stay neutral.
expected_sections = shared_sections(base)
license_bytes = (standard / "SKILL.md.license").read_bytes()
for profile, prefer_more in ((fine, True), (codex, False)):
    variant = (profile / "SKILL.md").read_text()
    assert "\nname: commit\n" in variant
    assert shared_sections(variant) == expected_sections
    assert ("prefer more commits" in variant) == prefer_more
    assert "independently revertible" not in variant
    assert "include both sides and update references" not in variant
    assert "Creates atomic" not in variant
    assert len(variant.splitlines()) < 150
    assert license_bytes == (profile / "SKILL.md.license").read_bytes()

for profile, chosen in (("standard", standard), ("fine-grained", fine)):
    assert (artifacts / profile / ".claude/skills/commit").resolve() == chosen
