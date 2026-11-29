import { Capacitor } from "@capacitor/core"
import { Browser } from "@capacitor/browser"

export const isNative = Capacitor.isNativePlatform()

/** 신청 사이트·원문 공지는 앱 안이 아니라 외부 브라우저로 연다 */
export async function openExternal(url: string): Promise<void> {
  if (isNative) {
    await Browser.open({ url, presentationStyle: "fullscreen" })
  } else {
    window.open(url, "_blank", "noopener,noreferrer")
  }
}
