import { defineConfig } from 'vite'

// 백그라운드 러너는 앱과 별도 JS 환경이라 모듈을 못 읽는다.
// src/runner/background.ts와 그 의존성(판정·알림 계획)을 파일 하나(IIFE)로 묶어
// public/runners/background.js에 둔다 → 앱 빌드 때 dist로 복사되고 Capacitor가 APK에 넣는다.
export default defineConfig({
  publicDir: false,
  build: {
    outDir: 'public/runners',
    emptyOutDir: false,
    target: 'es2017',
    minify: false,
    lib: {
      entry: 'src/runner/background.ts',
      formats: ['iife'],
      name: 'ScholarshipRunner',
      fileName: () => 'background.js',
    },
  },
})
