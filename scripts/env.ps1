# Dot-source this to use the project-local toolchain in .tools\
#   . .\scripts\env.ps1
$root = Split-Path -Parent $PSScriptRoot
$tools = Join-Path $root '.tools'
$jdk = Get-ChildItem $tools -Directory -Filter 'jdk-*' | Select-Object -First 1
$env:JAVA_HOME = $jdk.FullName
$env:ANDROID_HOME = Join-Path $tools 'android-sdk'
$env:ANDROID_SDK_ROOT = $env:ANDROID_HOME
$env:PUB_CACHE = Join-Path $tools 'pub-cache'
$env:GRADLE_USER_HOME = Join-Path $tools 'gradle-home'
$env:ANDROID_USER_HOME = Join-Path $tools 'android-user-home'
$env:FLUTTER_SUPPRESS_ANALYTICS = 'true'
$env:Path = @(
  (Join-Path $tools 'flutter\bin'),
  (Join-Path $env:JAVA_HOME 'bin'),
  (Join-Path $env:ANDROID_HOME 'cmdline-tools\latest\bin'),
  (Join-Path $env:ANDROID_HOME 'platform-tools'),
  $env:Path
) -join ';'
