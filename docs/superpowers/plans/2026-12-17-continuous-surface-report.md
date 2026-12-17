# Continuous transition surface and wallpaper

- Replaced transparent app fill with an opaque moving surface; rendered width
  drives complementary app-content/icon-artwork blending.
- Removed early handoff and the mandatory second icon landing animation.
  Source ownership changes only after all channels settle at matching geometry.
- Preserved source-direction launch, fixed-pixel opening radius, gesture
  momentum and reversals. Following the supplied side-by-side clip, the owner
  selected iOS 18 (left). Removed early tall-card stretching and pose clamping;
  inward travel now leads shared width/height growth (0.8 position response).
- Bundled the owner-supplied `think-different.jpg` unmodified as Home default;
  source/creator/license uncertainty is documented in the asset README.
- Red test reproduced transparent return (alpha 0.89468 instead of 1).
- Native QML full suite: 79 passed, 0 failed. Expected missing-wallpaper warnings.
  Latest log: `C:\Users\fredd\AppData\Local\Temp\opencode\ios18-reference-final.txt`.
- Native Windows build succeeded. Nonfatal Qt CMake policy and Vulkan-header
  discovery warnings remain. Normal-speed visual acceptance is still required;
  this does not claim private Apple/ColorOS physics or a whole-engine rewrite.
- Earlier Python full-suite Linux/kernel-artifact errors and CTest diagnostic
  uncertainty were not rechecked in this focused QML pass.
