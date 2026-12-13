# Envoie le zip d'une version (dist/, construit par build.py) sur CurseForge, avec son changelog,
# rattaché à la version du jeu tirée de l'Interface du .toc (16001 -> 1.60.1, WoW Forever).
# Version « -beta » / « -alpha » : fichier bêta / alpha ; sinon « release ».
#
# usage : CF_API_KEY=... python -P tools/release/curseforge.py v0.9.1 [--dry-run]
#   --dry-run : trouve la version du jeu et vérifie les fichiers, n'envoie rien.
#   CF_GAME_VERSIONS=<id>[,<id>] : identifiants CurseForge de version du jeu, si le nom ne suffit pas.
# Méthode reprise d'OpenMap (tools/package/curseforge.py, licence MIT).
import json, os, re, sys, urllib.request, uuid

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
NAME = "RogueTips"
API = "https://wow.curseforge.com/api"

args = [a for a in sys.argv[1:] if not a.startswith("--")]
if len(args) != 1:
    sys.exit("usage : python -P tools/release/curseforge.py vX.Y.Z [--dry-run]")
tag = args[0]
dry = "--dry-run" in sys.argv
token = os.environ.get("CF_API_KEY", "")
if not token:
    sys.exit("CF_API_KEY n'est pas défini (secret du dépôt GitHub)")

toc = open(os.path.join(ROOT, NAME + ".toc"), encoding="utf-8").read()
project = re.search(r"^## X-Curse-Project-ID:\s*(\d+)", toc, re.M)
interface = re.search(r"^## Interface:\s*(\d+)", toc, re.M)
if not project or not interface:
    sys.exit("le .toc n'a pas de X-Curse-Project-ID ou d'Interface")
n = int(interface.group(1))
game_version = "%d.%d.%d" % (n // 10000, n // 100 % 100, n % 100)

zip_path = os.path.join(ROOT, "dist", "%s-%s.zip" % (NAME, tag))
notes_path = os.path.join(ROOT, "dist", "%s-%s-changelog.md" % (NAME, tag))
for p in (zip_path, notes_path):
    if not os.path.exists(p):
        sys.exit("%s manque : lancer d'abord tools/release/build.py %s" % (os.path.relpath(p, ROOT), tag))


def request(url, data=None, headers=None):
    req = urllib.request.Request(url, data=data, headers=dict({"X-Api-Token": token}, **(headers or {})))
    with urllib.request.urlopen(req, timeout=120) as r:
        return json.loads(r.read().decode("utf-8") or "null")


ids = [int(i) for i in os.environ.get("CF_GAME_VERSIONS", "").replace(" ", "").split(",") if i]
if not ids:
    found = [v for v in request(API + "/game/versions") if v.get("name") == game_version]
    if len(found) != 1:
        sys.exit("CurseForge a %d versions du jeu nommées %s (Interface %d) : définir CF_GAME_VERSIONS"
                 % (len(found), game_version, n))
    ids = [found[0]["id"]]

release = "alpha" if "-alpha" in tag else "beta" if "-beta" in tag else "release"
meta = {
    "changelog": open(notes_path, encoding="utf-8").read(),
    "changelogType": "markdown",
    "displayName": "%s %s" % (NAME, tag),
    "gameVersions": ids,
    "releaseType": release,
}
print("projet %s, version du jeu %s %s, %s, %s" % (project.group(1), game_version, ids, release,
                                                  os.path.relpath(zip_path, ROOT)))
if dry:
    print("essai à blanc : rien n'est envoyé")
    sys.exit(0)

boundary = uuid.uuid4().hex
body = b"".join([
    b"--%s\r\nContent-Disposition: form-data; name=\"metadata\"\r\n\r\n" % boundary.encode(),
    json.dumps(meta).encode("utf-8"),
    b"\r\n--%s\r\nContent-Disposition: form-data; name=\"file\"; filename=\"%s\"\r\nContent-Type: application/zip\r\n\r\n"
    % (boundary.encode(), os.path.basename(zip_path).encode()),
    open(zip_path, "rb").read(),
    b"\r\n--%s--\r\n" % boundary.encode(),
])
out = request("%s/projects/%s/upload-file" % (API, project.group(1)), body,
              {"Content-Type": "multipart/form-data; boundary=" + boundary})
print("envoyé : fichier %s" % (out or {}).get("id"))
