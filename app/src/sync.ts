// 장학금 목록 받기. 받은 목록은 기기에 보관해 오프라인에서도 보이게 한다.
// 요청에는 개인정보를 전혀 싣지 않는다 (모든 학생이 같은 파일을 받음).
import { isPostsFile } from "./core"
import { K } from "./keys"
import { load, save } from "./storage"
import type { PostsFile } from "./types"

export const POSTS_URL: string = import.meta.env.VITE_POSTS_URL || "/posts.json"

/** 상대 주소면 지금 페이지 기준 절대 주소로 (러너는 별도 환경이라 절대 주소가 필요) */
export function absolutePostsUrl(): string {
  try {
    return new URL(POSTS_URL, window.location.href).toString()
  } catch {
    return POSTS_URL
  }
}

export type Cached = { file: PostsFile | null; lastSync: string | null }

export async function loadCached(): Promise<Cached> {
  const [file, lastSync] = await Promise.all([load<PostsFile | null>(K.posts, null), load<string | null>(K.lastSync, null)])
  return { file: isPostsFile(file) ? file : null, lastSync }
}

/** 서버에서 새 목록을 받아 저장한다. 실패하면 예외 (호출한 쪽은 보관본을 계속 쓴다). */
export async function fetchPosts(): Promise<Cached> {
  const url = absolutePostsUrl()
  const sep = url.includes("?") ? "&" : "?"
  const res = await fetch(`${url}${sep}t=${Date.now()}`, { cache: "no-store" }) // CDN·WebView 캐시 우회
  if (!res.ok) throw new Error(`HTTP ${res.status}`)
  const file = await res.json()
  if (!isPostsFile(file)) throw new Error("알 수 없는 posts.json 형식")
  const lastSync = new Date().toISOString()
  await Promise.all([save(K.posts, file), save(K.lastSync, lastSync), save(K.postsUrl, url)])
  return { file, lastSync }
}
