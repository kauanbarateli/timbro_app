// As duas saídas da extensão. O Chrome e o Chromium usam a mesma pasta; o manifesto de cada uma
// está em manifests/<nome>.json.
export const targets = {
  firefox: { outDir: "dist", esbuild: "firefox140", icons: "icons", iconType: ".svg" },
  // O Chrome não aceita SVG nos ícones do manifesto: leva os PNG de icons-chrome/.
  chrome: { outDir: "dist-chrome", esbuild: "chrome110", icons: "icons-chrome", iconType: ".png" },
};
