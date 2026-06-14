# build_native.ps1 — build the native Vulkan bridge on Windows
# Prerequisites: CMake 3.21+, Vulkan SDK (with glslc), Visual Studio 2022 or
#                Visual Studio Build Tools (C++ workload), Git.
#
# Usage:
#   .\scripts\build_native.ps1           # Release
#   .\scripts\build_native.ps1 -Debug    # Debug

param([switch]$Debug)

$config = if ($Debug) { "Debug" } else { "Release" }
$root   = Split-Path $PSScriptRoot -Parent
$build  = Join-Path $root "build"

# Locate CMake — prefer VS-bundled, fall back to PATH
$cmake = Get-Command cmake -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Source
if (-not $cmake) {
  $cmake = "C:\Program Files\Microsoft Visual Studio\2022\Community\Common7\IDE\CommonExtensions\Microsoft\CMake\CMake\bin\cmake.exe"
}
if (-not (Test-Path $cmake)) { Write-Error "cmake not found"; exit 1 }

# Locate Vulkan SDK — try registry / known paths
if (-not $env:VULKAN_SDK) {
  foreach ($p in @("E:\VulkanSDK\sdk_1_4_309","C:\VulkanSDK\1.4.304.1","C:\VulkanSDK")) {
    if (Test-Path "$p\Include") { $env:VULKAN_SDK = $p; break }
  }
}
if (-not $env:VULKAN_SDK) { Write-Warning "VULKAN_SDK not set — cmake may not find Vulkan" }

Write-Host "==> Configuring ($config) with Vulkan SDK: $env:VULKAN_SDK"
& $cmake -S "$root\native" -B $build -DCMAKE_BUILD_TYPE=$config
if ($LASTEXITCODE -ne 0) { Write-Error "CMake configure failed"; exit 1 }

Write-Host "==> Building..."
& $cmake --build $build --config $config --parallel
if ($LASTEXITCODE -ne 0) { Write-Error "CMake build failed"; exit 1 }

# Visual Studio multi-config generators place output in Release/ subdir.
# Flatten to lib/native/ so Dart FFI can find the DLLs.
$libDir = "$root\lib\native"
foreach ($dll in Get-ChildItem "$libDir\$config\*.dll" -ErrorAction SilentlyContinue) {
  Copy-Item $dll.FullName "$libDir\$($dll.Name)" -Force
  Write-Host "  Copied $($dll.Name)"
}

Write-Host ""
Write-Host "Build complete."
Write-Host "  Libraries : $root\lib\native\"
Write-Host "  Shaders   : $root\assets\shaders\"
Write-Host ""
Write-Host "Run the demo with:"
Write-Host "  dart run bin\dart_vulkan.dart"
