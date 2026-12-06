import { AnimatePresence, motion } from 'motion/react'
import { CheckCircle2, Info, TriangleAlert, XCircle, type LucideIcon } from 'lucide-react'
import { createContext, useCallback, useContext, useMemo, useRef, useState, type ReactNode } from 'react'

type Kind = 'success' | 'error' | 'info' | 'warning'

interface ToastItem {
  id: number
  kind: Kind
  message: string
}

const ICON: Record<Kind, { icon: LucideIcon; color: string }> = {
  success: { icon: CheckCircle2, color: 'text-sprout' },
  error: { icon: XCircle, color: 'text-[#ff8a80]' },
  warning: { icon: TriangleAlert, color: 'text-wheat' },
  info: { icon: Info, color: 'text-[#7cc8d8]' },
}

type ToastApi = Record<Kind, (message: string) => void>

const ToastContext = createContext<ToastApi | null>(null)

/** One way to confirm an action or report a problem, so they all look alike. */
export function ToastProvider({ children }: { children: ReactNode }) {
  const [items, setItems] = useState<ToastItem[]>([])
  const nextId = useRef(1)

  const push = useCallback((kind: Kind, message: string) => {
    const id = nextId.current++
    // Newest replaces the stack beyond three, so toasts never pile up.
    setItems((list) => [...list.slice(-2), { id, kind, message }])
    setTimeout(() => setItems((list) => list.filter((t) => t.id !== id)), kind === 'error' ? 6000 : 3500)
  }, [])

  const api = useMemo<ToastApi>(
    () => ({
      success: (m) => push('success', m),
      error: (m) => push('error', m),
      info: (m) => push('info', m),
      warning: (m) => push('warning', m),
    }),
    [push],
  )

  return (
    <ToastContext.Provider value={api}>
      {children}
      <div
        aria-live="polite"
        className="pointer-events-none fixed inset-x-0 bottom-5 z-[100] flex flex-col items-center gap-2 px-4"
      >
        <AnimatePresence>
          {items.map((t) => {
            const { icon: Icon, color } = ICON[t.kind]
            return (
              <motion.div
                key={t.id}
                layout
                initial={{ opacity: 0, y: 20, scale: 0.95 }}
                animate={{ opacity: 1, y: 0, scale: 1 }}
                exit={{ opacity: 0, y: 10, scale: 0.97 }}
                transition={{ duration: 0.25, ease: [0.25, 1, 0.5, 1] }}
                className="pointer-events-auto flex max-w-md items-center gap-3 rounded-2xl bg-ink px-4 py-3 text-sm font-medium text-white shadow-lift"
              >
                <Icon className={`size-5 shrink-0 ${color}`} />
                <span>{t.message}</span>
              </motion.div>
            )
          })}
        </AnimatePresence>
      </div>
    </ToastContext.Provider>
  )
}

export function useToast(): ToastApi {
  const api = useContext(ToastContext)
  if (!api) throw new Error('useToast must be used inside ToastProvider')
  return api
}
