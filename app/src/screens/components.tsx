import { Check, Info } from "lucide-react"
import { ddayLabel } from "../core"
import type { Verdict } from "../types"

export function StatusBadge({ status }: { status: Verdict }) {
  const matched = status === "충족"
  return (
    <span className={`badge ${matched ? "badge-ok" : "badge-check"}`}>
      {matched && <Check size={12} strokeWidth={3} />}
      {!matched && <Info size={12} strokeWidth={2.5} />}
      {status}
    </span>
  )
}

export function DdayBadge({ days }: { days: number | null }) {
  const cls = days == null ? "badge-check" : days <= 3 ? "badge-urgent" : "badge-dday"
  return <span className={`badge ${cls}`}>{ddayLabel(days)}</span>
}

/** "2026-11-28T18:05:00+09:00" → "오늘 18:05", "어제 22:00", "11월 27일 14:00" (기기 시간대) */
export function formatWhen(iso: string | null, now = new Date()): string {
  if (!iso) return ""
  const d = new Date(iso)
  if (Number.isNaN(d.getTime())) return ""
  const hm = `${String(d.getHours()).padStart(2, "0")}:${String(d.getMinutes()).padStart(2, "0")}`
  const startOf = (x: Date) => new Date(x.getFullYear(), x.getMonth(), x.getDate()).getTime()
  const diff = Math.round((startOf(now) - startOf(d)) / 86_400_000)
  if (diff === 0) return `오늘 ${hm}`
  if (diff === 1) return `어제 ${hm}`
  return `${d.getMonth() + 1}월 ${d.getDate()}일 ${hm}`
}

export function formatDay(day: string | null): string {
  return day ? day.replace(/-/g, ".") : ""
}
