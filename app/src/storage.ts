// 기기 저장소 — 프로필·신청 기록·알림 기록·마지막 목록. 기기 밖으로 보내지 않는다.
// 웹 미리보기에서는 Preferences가 localStorage를 쓴다.
import { Preferences } from "@capacitor/preferences"
import { STORE_GROUP } from "./keys"

let ready: Promise<void> | null = null
function configure() {
  ready ??= Preferences.configure({ group: STORE_GROUP })
  return ready
}

export async function load<T>(key: string, fallback: T): Promise<T> {
  await configure()
  const { value } = await Preferences.get({ key })
  if (value == null) return fallback
  try {
    return JSON.parse(value) as T
  } catch {
    return fallback
  }
}

export async function save(key: string, value: unknown): Promise<void> {
  await configure()
  await Preferences.set({ key, value: JSON.stringify(value) })
}

export async function remove(key: string): Promise<void> {
  await configure()
  await Preferences.remove({ key })
}
