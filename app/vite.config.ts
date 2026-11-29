import { defineConfig } from 'vite'
import react from '@vitejs/plugin-react'
import tailwindcss from '@tailwindcss/vite'
import path from 'node:path'

// Figma Make 전용 플러그인을 걷어 내고 React·Tailwind·`@` 별칭만 남긴 설정.
// base를 './'로 두어 Capacitor(안드로이드 WebView)에서 상대 경로로 자원을 읽게 한다.
export default defineConfig({
  base: './',
  plugins: [react(), tailwindcss()],
  resolve: {
    alias: {
      '@': path.resolve(__dirname, './src'),
    },
  },
})
