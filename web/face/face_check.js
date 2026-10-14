// The face check in the browser: the front camera in a <video>, and
// MediaPipe's face landmarker looking at each frame - all on this
// device. Nothing is sent anywhere; the app uploads only the photo the
// traveller chooses to.
//
// MediaPipe (Apache 2.0) is served from this folder, not a CDN, so no
// code from another site runs inside the app. See README.md here.

import { FaceLandmarker, FilesetResolver } from "./vision_bundle.mjs";

const BASE = new URL(".", import.meta.url).href;

let landmarkerPromise = null;

function landmarker() {
  if (!landmarkerPromise) {
    const files = {
      wasmLoaderPath: BASE + "vision_wasm_internal.js",
      wasmBinaryPath: BASE + "vision_wasm_internal.wasm",
    };
    const options = (delegate) => ({
      baseOptions: { modelAssetPath: BASE + "face_landmarker.task", delegate },
      runningMode: "VIDEO",
      numFaces: 2,
      outputFaceBlendshapes: true,
    });

    landmarkerPromise = FaceLandmarker.createFromOptions(files, options("GPU"))
      .catch(() => FaceLandmarker.createFromOptions(files, options("CPU")))
      .catch((e) => {
        landmarkerPromise = null;
        throw e;
      });
  }

  return landmarkerPromise;
}

/// Whether this browser can run the face check at all.
export async function supported() {
  return (
    !!navigator.mediaDevices?.getUserMedia &&
    (await FilesetResolver.isSimdSupported())
  );
}

/// How far the nose tip (landmark 1) sits from the middle of the outer
/// eye corners (33 and 263), against the distance between them - positive
/// towards the person's own left (the right of the picture, which isn't
/// mirrored). A real head turning moves the nose out; a photo or a screen
/// turned the same way doesn't. Null when the points are missing.
function depthOf(points) {
  const nose = points[1], a = points[33], b = points[263];
  if (!nose || !a || !b) return null;
  const apart = Math.abs(b.x - a.x);
  if (apart < 0.01) return null;
  return (nose.x - (a.x + b.x) / 2) / apart;
}

/// The head's turn in degrees from that, positive to the person's left:
/// the nose stands about half the eye-corner distance out from the face.
function turnOf(depth) {
  return depth == null ? null : (Math.atan(depth / 0.5) * 180) / Math.PI;
}

/// Opens the front camera and starts looking. onFrame(width, height,
/// faces, x, y, w, h, eyesOpen, turn, depth) is called several times a
/// second: the picture's size, how many faces about as big as the
/// biggest, that face's box in pixels, how open its eyes are (0-1, or -1
/// when unknown), and its turn and depth (see above; -999 when unknown).
export async function open(onFrame) {
  const [stream, finder] = await Promise.all([
    navigator.mediaDevices.getUserMedia({
      video: { facingMode: "user", width: { ideal: 1280 }, height: { ideal: 720 } },
      audio: false,
    }),
    landmarker(),
  ]).catch((e) => {
    throw new Error(e && e.name ? e.name : String(e));
  });

  const video = document.createElement("video");
  video.setAttribute("playsinline", "");
  video.muted = true;
  video.autoplay = true;
  Object.assign(video.style, {
    width: "100%",
    height: "100%",
    objectFit: "cover",
    borderRadius: "50%",
    transform: "scaleX(-1)",
    background: "#000",
  });
  video.srcObject = stream;

  await new Promise((resolve) => {
    if (video.readyState >= 2) resolve();
    else video.addEventListener("loadeddata", resolve, { once: true });
  });
  await video.play().catch(() => {});

  let running = true;
  let frame = 0;
  let last = -1;

  const look = () => {
    if (!running) return;
    frame = requestAnimationFrame(look);

    const now = performance.now();
    if (now - last < 120 || video.readyState < 2 || !video.videoWidth) return;
    last = now;

    let result;
    try {
      result = finder.detectForVideo(video, now);
    } catch (_) {
      return;
    }

    const vw = video.videoWidth;
    const vh = video.videoHeight;
    const boxes = (result.faceLandmarks || []).map((points) => {
      let minX = 1, minY = 1, maxX = 0, maxY = 0;
      for (const p of points) {
        if (p.x < minX) minX = p.x;
        if (p.y < minY) minY = p.y;
        if (p.x > maxX) maxX = p.x;
        if (p.y > maxY) maxY = p.y;
      }
      return { x: minX * vw, y: minY * vh, w: (maxX - minX) * vw, h: (maxY - minY) * vh };
    });

    if (!boxes.length) {
      onFrame(vw, vh, 0, 0, 0, 0, 0, -1, -999, -999);
      return;
    }

    let biggest = 0;
    boxes.forEach((b, i) => {
      if (b.w > boxes[biggest].w) biggest = i;
    });
    const face = boxes[biggest];
    const faces = boxes.filter((b) => b.w >= face.w / 2).length;

    let eyesOpen = -1;
    const shapes = result.faceBlendshapes && result.faceBlendshapes[biggest];
    if (shapes && shapes.categories) {
      let left = null, right = null;
      for (const c of shapes.categories) {
        if (c.categoryName === "eyeBlinkLeft") left = c.score;
        if (c.categoryName === "eyeBlinkRight") right = c.score;
      }
      if (left != null && right != null) eyesOpen = 1 - Math.max(left, right);
    }

    const depth = depthOf(result.faceLandmarks[biggest]);
    const turn = turnOf(depth);

    onFrame(vw, vh, faces, face.x, face.y, face.w, face.h, eyesOpen,
      turn == null ? -999 : turn, depth == null ? -999 : depth);
  };

  frame = requestAnimationFrame(look);

  return {
    video,

    pause() {
      running = false;
      cancelAnimationFrame(frame);
    },

    resume() {
      if (running) return;
      running = true;
      frame = requestAnimationFrame(look);
    },

    /// The photo as JPEG bytes - as others see you, not mirrored.
    async capture() {
      const canvas = document.createElement("canvas");
      canvas.width = video.videoWidth;
      canvas.height = video.videoHeight;
      canvas.getContext("2d").drawImage(video, 0, 0);
      const blob = await new Promise((resolve) => canvas.toBlob(resolve, "image/jpeg", 0.88));
      return new Uint8Array(await blob.arrayBuffer());
    },

    stop() {
      running = false;
      cancelAnimationFrame(frame);
      stream.getTracks().forEach((t) => t.stop());
      video.srcObject = null;
    },
  };
}
