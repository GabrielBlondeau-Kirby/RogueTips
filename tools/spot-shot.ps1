<#
Ajoute la capture d'écran d'un spot de crochetage à RogueTips.

  powershell -File tools\spot-shot.ps1 -Id durnholde
  powershell -File tools\spot-shot.ps1 -Id durnholde -Shot "D:\...\WoWScrnShot_112826_181312.jpg"

Sans -Shot : la dernière capture du dossier Screenshots de WoW Forever.
La capture est recadrée au centre en 3:2, réduite en 512x341 dans une image 512x512
(le jeu préfère des côtés en puissance de 2), puis écrite en TGA 32 bits dans
Media\Spots\<Id>.tga. LockpickShots.lua est ensuite régénéré d'après les TGA présents.
Les ids des spots sont dans LockpickData.lua (champ id).
#>
param(
    [Parameter(Mandatory = $true)][string]$Id,
    [string]$Shot,
    [string]$Screenshots = "D:\World of Warcraft\_forever_\Screenshots"
)
$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Drawing

$root = Split-Path -Parent $PSScriptRoot
$data = Get-Content -Raw -Encoding UTF8 (Join-Path $root "LockpickData.lua")
if ($data -notmatch "id = `"$Id`"") { throw "Spot inconnu : $Id (voir les champs id de LockpickData.lua)" }

if (-not $Shot) {
    $last = Get-ChildItem $Screenshots -File | Where-Object { $_.Extension -in ".jpg", ".png", ".tga" } |
        Sort-Object LastWriteTime | Select-Object -Last 1
    if (-not $last) { throw "Aucune capture dans $Screenshots" }
    $Shot = $last.FullName
}
Write-Host "Capture : $Shot"

$W, $H, $SIDE = 512, 341, 512
$src = [System.Drawing.Image]::FromFile($Shot)
try {
    # Recadrage centré au rapport 3:2 (celui de la vignette).
    $ratio = $W / $H
    if ($src.Width / $src.Height -gt $ratio) {
        $ch = $src.Height; $cw = [int]($ch * $ratio)
    } else {
        $cw = $src.Width; $ch = [int]($cw / $ratio)
    }
    $cx = [int](($src.Width - $cw) / 2); $cy = [int](($src.Height - $ch) / 2)
    $bmp = New-Object System.Drawing.Bitmap $SIDE, $SIDE, ([System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
    $g.Clear([System.Drawing.Color]::Black)
    $g.DrawImage($src, (New-Object System.Drawing.Rectangle 0, 0, $W, $H),
        (New-Object System.Drawing.Rectangle $cx, $cy, $cw, $ch), [System.Drawing.GraphicsUnit]::Pixel)
    $g.Dispose()
} finally { $src.Dispose() }

# TGA non compressé, 32 bits, origine en haut à gauche.
$out = Join-Path $root "Media\Spots\$Id.tga"
New-Item -ItemType Directory -Force (Split-Path $out) | Out-Null
$bytes = New-Object byte[] (18 + $SIDE * $SIDE * 4)
$bytes[2] = 2
$bytes[12] = $SIDE -band 255; $bytes[13] = $SIDE -shr 8
$bytes[14] = $SIDE -band 255; $bytes[15] = $SIDE -shr 8
$bytes[16] = 32; $bytes[17] = 0x28
$rect = New-Object System.Drawing.Rectangle 0, 0, $SIDE, $SIDE
$lock = $bmp.LockBits($rect, [System.Drawing.Imaging.ImageLockMode]::ReadOnly, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
[System.Runtime.InteropServices.Marshal]::Copy($lock.Scan0, $bytes, 18, $SIDE * $SIDE * 4)  # BGRA, comme le TGA
$bmp.UnlockBits($lock); $bmp.Dispose()
[System.IO.File]::WriteAllBytes($out, $bytes)
Write-Host "Écrit : $out"

# LockpickShots.lua : un id par TGA présent.
$ids = Get-ChildItem (Split-Path $out) -Filter *.tga | ForEach-Object { $_.BaseName } | Sort-Object
$lines = @(
    "-- Captures d'écran des spots (Media\Spots\<id>.tga), affichées dans la page Crochetage.",
    "-- Fichier généré par tools\spot-shot.ps1 : ne pas modifier à la main.",
    "local _, ns = ...",
    "ns.lockpickShots = {"
) + ($ids | ForEach-Object { "    [`"$_`"] = true," }) + @("}")
$utf8 = New-Object System.Text.UTF8Encoding $false
[System.IO.File]::WriteAllText((Join-Path $root "LockpickShots.lua"), (($lines -join "`n") + "`n"), $utf8)
Write-Host "LockpickShots.lua : $($ids.Count) capture(s). Nouvelle image : redémarrez le jeu (un /reload ne voit pas les fichiers ajoutés)."
