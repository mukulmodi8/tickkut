"use client";
import { useEffect, useRef, useState } from "react";
import jsQR from "jsqr";

/** Phone camera that reads a guest's ticket QR and hands its entry code to onCode. The same code is ignored for 4 seconds. */
export default function QrScan({ onCode, onClose }: { onCode: (code: string) => void; onClose: () => void }) {
  const video = useRef<HTMLVideoElement>(null);
  const [error, setError] = useState("");
  const said = useRef(onCode);
  said.current = onCode;

  useEffect(() => {
    let stream: MediaStream | null = null, frame = 0, stopped = false;
    let last = "", lastAt = 0;
    const canvas = document.createElement("canvas");
    const ctx = canvas.getContext("2d", { willReadFrequently: true });

    const tick = () => {
      if (stopped) return;
      const v = video.current;
      if (v && ctx && v.readyState >= 2 && v.videoWidth) {
        const scale = Math.min(1, 640 / v.videoWidth);   // smaller frames read faster on old phones
        canvas.width = Math.round(v.videoWidth * scale);
        canvas.height = Math.round(v.videoHeight * scale);
        ctx.drawImage(v, 0, 0, canvas.width, canvas.height);
        const found = jsQR(ctx.getImageData(0, 0, canvas.width, canvas.height).data, canvas.width, canvas.height, { inversionAttempts: "dontInvert" });
        const code = found?.data.trim().toUpperCase().match(/^[A-Z0-9]{6,8}$/)?.[0];
        if (code && (code !== last || Date.now() - lastAt > 4000)) {
          last = code; lastAt = Date.now();
          navigator.vibrate?.(80);
          said.current(code);
        }
      }
      frame = requestAnimationFrame(tick);
    };

    (async () => {
      try {
        stream = await navigator.mediaDevices.getUserMedia({ video: { facingMode: "environment" }, audio: false });
        if (stopped) { stream.getTracks().forEach((t) => t.stop()); return; }
        const v = video.current!;
        v.srcObject = stream;
        await v.play();
        frame = requestAnimationFrame(tick);
      } catch (e) {
        const name = (e as Error)?.name;
        setError(name === "NotAllowedError" ? "Camera blocked. Allow camera for tickkut.com in your browser settings, or type the code below."
          : !navigator.mediaDevices ? "This browser can't open the camera here. Type the code below."
          : "Could not open the camera. Type the code below.");
      }
    })();

    return () => { stopped = true; cancelAnimationFrame(frame); stream?.getTracks().forEach((t) => t.stop()); };
  }, []);

  return (
    <div className="ci-scan">
      {error ? <p className="book-error" role="alert">{error}</p> : (
        <div className="ci-cam">
          <video ref={video} muted playsInline aria-label="Camera view for scanning tickets" />
          <span className="ci-aim" aria-hidden="true" />
        </div>
      )}
      <p className="muted fine">{error ? "" : "Point at the QR code on the guest's ticket. "}
        <button type="button" className="linkish" onClick={onClose}>Close camera</button></p>
    </div>
  );
}
