# Construit le zip d'une version de RogueTips à partir de son tag :
#   dist/RogueTips-<tag>.zip            le dossier RogueTips/ sans ce que .pkgmeta ignore,
#                                       @project-version@ remplacé par le tag
#   dist/RogueTips-<tag>-changelog.md   la section de CHANGELOG.md pour cette version
#
# usage : python -P tools/release/build.py v0.9.1
# Sans dépendance (bibliothèque standard seulement). Lancé par .github/workflows/release.yml.
import io, os, re, subprocess, sys, tarfile, zipfile

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
NAME = "RogueTips"


def ignored():
    """Les chemins de la liste « ignore: » de .pkgmeta, plus les fichiers d'outillage."""
    out, inside = [".pkgmeta", ".github", "tools", ".gitignore", ".gitattributes"], False
    for line in open(os.path.join(ROOT, ".pkgmeta"), encoding="utf-8"):
        if re.match(r"^ignore:\s*$", line):
            inside = True
        elif inside:
            m = re.match(r"^\s+-\s+(.+?)\s*$", line)
            if m:
                out.append(m.group(1).strip("/"))
            elif line.strip() and not line.startswith(" "):
                inside = False
    return list(dict.fromkeys(out))


def skip(path, rules):
    return any(path == r or path.startswith(r + "/") for r in rules)


def changelog(version):
    """La section « ## <version> » de CHANGELOG.md (sans le v)."""
    text = open(os.path.join(ROOT, "CHANGELOG.md"), encoding="utf-8").read()
    m = re.search(r"^## %s\s*$(.*?)(?=^## |\Z)" % re.escape(version), text, re.M | re.S)
    if not m or not m.group(1).strip():
        sys.exit("CHANGELOG.md n'a pas de section « ## %s » : CurseForge exige un changelog" % version)
    return m.group(1).strip() + "\n"


def main():
    if len(sys.argv) != 2 or not re.match(r"^v\d+\.\d+\.\d+(-[\w.]+)?$", sys.argv[1]):
        sys.exit("usage : python -P tools/release/build.py vX.Y.Z[-beta]")
    tag = sys.argv[1]
    notes = changelog(tag[1:].split("-")[0] if "-" in tag else tag[1:])
    archive = subprocess.run(["git", "archive", "--format=tar", tag], cwd=ROOT, check=True,
                             capture_output=True).stdout
    rules = ignored()
    dist = os.path.join(ROOT, "dist")
    os.makedirs(dist, exist_ok=True)
    zip_path = os.path.join(dist, "%s-%s.zip" % (NAME, tag))
    count = 0
    with tarfile.open(fileobj=io.BytesIO(archive)) as tar, \
            zipfile.ZipFile(zip_path, "w", zipfile.ZIP_DEFLATED) as z:
        for member in tar.getmembers():
            if not member.isfile() or skip(member.name, rules):
                continue
            data = tar.extractfile(member).read()
            if member.name.endswith(".toc"):
                data = data.replace(b"@project-version@", tag.encode())
            z.writestr("%s/%s" % (NAME, member.name), data)
            count += 1
    with open(os.path.join(dist, "%s-%s-changelog.md" % (NAME, tag)), "w", encoding="utf-8", newline="\n") as f:
        f.write(notes)
    print("%s : %d fichiers, ignorés : %s" % (os.path.relpath(zip_path, ROOT), count, ", ".join(rules)))


main()
