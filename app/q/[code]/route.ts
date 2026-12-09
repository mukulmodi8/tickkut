import QRCode from "qrcode";

// QR picture of a guest's entry code, for the ticket on /bookings and the booking email: /q/AB12CD.png.
// It only draws the code it is given and reads nothing from the database, so it needs no sign-in.
// The host's door scanner reads the code from it; the check-in itself is still checked by check_in().
export async function GET(_request: Request, { params }: { params: Promise<{ code: string }> }) {
  const code = (await params).code.replace(/\.png$/i, "").toUpperCase();
  if (!/^[A-Z0-9]{6,8}$/.test(code)) return new Response("Not found", { status: 404 });
  const png = await QRCode.toBuffer(code, { type: "png", width: 360, margin: 2, errorCorrectionLevel: "M", color: { dark: "#1c0a10", light: "#ffffff" } });
  return new Response(new Uint8Array(png), {
    headers: { "Content-Type": "image/png", "Cache-Control": "public, max-age=31536000, immutable" },
  });
}
