import type { NextConfig } from "next";

const nextConfig: NextConfig = {
  poweredByHeader: false,
  reactStrictMode: true,
  // Dev only: lets a phone on the same Wi-Fi open the dev site at http://<this PC's IP>:5500.
  allowedDevOrigins: ["192.168.*.*"],
};

export default nextConfig;
