<#
.SYNOPSIS
  补齐 Flutter 平台工程文件（Android gradle wrapper 与 iOS 工程），不覆盖已有文件。

.DESCRIPTION
  仓库只提交了定制过的 Android 原生文件，gradle wrapper 与 iOS 工程由 Flutter SDK
  生成，避免二进制文件进版本库。首次克隆后执行一次即可：

      powershell -ExecutionPolicy Bypass -File tool\bootstrap_platforms.ps1

  如果只想构建 Android，加 -SkipIos。
#>
param(
    [string]$FlutterCommand = "flutter",
    [switch]$SkipIos
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
Push-Location $root
try {
    $platforms = if ($SkipIos) { "android" } else { "android,ios" }
    $scaffold = Join-Path ([System.IO.Path]::GetTempPath()) ("njit_pocket_scaffold_" + [guid]::NewGuid().ToString("N"))

    Write-Host "-> 生成临时工程：$scaffold"
    & $FlutterCommand create --no-pub --platforms=$platforms --org cn.edu.njit --project-name njit_pocket $scaffold
    if ($LASTEXITCODE -ne 0) { throw "flutter create 执行失败，请确认 flutter 已加入 PATH" }

    $androidDir = Join-Path $root "android"
    New-Item -ItemType Directory -Force -Path (Join-Path $androidDir "gradle\wrapper") | Out-Null

    $wrapperFiles = @("gradlew", "gradlew.bat", "gradle\wrapper\gradle-wrapper.jar")
    foreach ($relative in $wrapperFiles) {
        $target = Join-Path $androidDir $relative
        $source = Join-Path $scaffold ("android\" + $relative)
        if (-not (Test-Path $target)) {
            Copy-Item -Force $source $target
            Write-Host "-> 已补齐 android\$relative"
        }
    }

    if (-not $SkipIos) {
        $iosTarget = Join-Path $root "ios"
        if (-not (Test-Path $iosTarget)) {
            Copy-Item -Recurse (Join-Path $scaffold "ios") $iosTarget
            Write-Host "-> 已生成 ios/ 工程"
        }
    }

    Write-Host "完成。接下来执行：flutter pub get"
}
finally {
    if ($scaffold -and (Test-Path $scaffold)) {
        Remove-Item -Recurse -Force $scaffold -ErrorAction SilentlyContinue
    }
    Pop-Location
}
