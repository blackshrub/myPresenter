// CanvasKit normally shares one offscreen surface. A browser without bitmap
// transfer needs the on-screen path for both Flutter and the output monitors.
const canMakeBitmap = typeof globalThis.createImageBitmap === 'function';
const bitmapTransfer = canMakeBitmap &&
  document.createElement('canvas').getContext('bitmaprenderer') !== null;

if (!canMakeBitmap) {
  // Flutter 3.50 turns the VideoFrame from ImageDecoder into an ImageBitmap.
  // With no converter, let CanvasKit decode JPEG and PNG itself on this page.
  // Flutter checks for the property even when its value is undefined.
  Reflect.deleteProperty(globalThis, 'createImageBitmap');
  Reflect.deleteProperty(globalThis, 'ImageDecoder');
}

// Choose the CanvasKit variant only after checking the full decoder path.
// The Chromium variant omits the software image codecs.
{{flutter_js}}
{{flutter_build_config}}

_flutter.loader.load({
  config: bitmapTransfer ? {} : {
    renderer: 'canvaskit',
    canvasKitForceMultiSurfaceRasterizer: true,
  },
});
