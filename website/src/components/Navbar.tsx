import { useState } from 'react'
import { Link } from 'react-router-dom'
import { motion, AnimatePresence } from 'motion/react'

const links = [
  { label: 'features', href: '/#features' },
  { label: 'how it works', href: '/#how' },
  { label: 'privacy', href: '/#privacy' },
  { label: 'questions', href: '/#faq' },
]

/** Two interlinked rings — the Duet mark, drawn in code so it's crisp at any size. */
export function DuetMark({ size = 26, stroke = 'currentColor' }: { size?: number; stroke?: string }) {
  return (
    <svg width={size} height={size * 0.62} viewBox="0 0 100 62" fill="none" aria-hidden>
      <circle cx="31" cy="31" r="25" stroke={stroke} strokeWidth="9" />
      <circle cx="69" cy="31" r="25" stroke={stroke} strokeWidth="9" opacity="0.55" />
    </svg>
  )
}

export default function Navbar() {
  const [open, setOpen] = useState(false)
  return (
    <header className="fixed top-0 left-0 w-full z-50">
      <div className="bg-gradient-to-b from-paper via-paper/85 to-transparent backdrop-blur-[3px]">
        <nav className="max-w-6xl mx-auto flex items-center justify-between px-6 md:px-10 py-5 md:py-7">
          <Link to="/" className="flex items-center gap-2.5 text-ink">
            <DuetMark />
            <span className="font-display text-2xl tracking-tight">
              MyDuet
            </span>
          </Link>

          <div className="hidden md:flex items-center gap-8">
            {links.map((l) => (
              <a
                key={l.label}
                href={l.href}
                className="text-sm lowercase tracking-wide text-ink-soft hover:text-ink transition-colors"
              >
                {l.label}
              </a>
            ))}
          </div>

          <div className="flex items-center gap-3">
            <a
              href="/#download"
              className="hidden sm:inline-flex items-center gap-2 bg-ink text-paper text-sm rounded-full px-5 py-2.5 hover:scale-[1.03] transition-transform"
            >
              Get the app <span aria-hidden>→</span>
            </a>
            <button
              onClick={() => setOpen(!open)}
              className="md:hidden relative w-9 h-9 grid place-items-center"
              aria-label="Menu"
            >
              <span
                className={`absolute h-[1.5px] w-5 bg-ink transition-all ${open ? 'rotate-45' : '-translate-y-[4px]'}`}
              />
              <span
                className={`absolute h-[1.5px] w-5 bg-ink transition-all ${open ? '-rotate-45' : 'translate-y-[4px]'}`}
              />
            </button>
          </div>
        </nav>
      </div>

      <AnimatePresence>
        {open && (
          <motion.div
            initial={{ opacity: 0, y: -12 }}
            animate={{ opacity: 1, y: 0 }}
            exit={{ opacity: 0, y: -12 }}
            transition={{ duration: 0.25 }}
            className="md:hidden mx-4 rounded-2xl bg-paper/95 backdrop-blur-md border border-ink/10 shadow-xl px-6 py-5 flex flex-col gap-4"
          >
            {links.map((l) => (
              <a
                key={l.label}
                href={l.href}
                onClick={() => setOpen(false)}
                className="text-lg font-display text-ink"
              >
                {l.label}
              </a>
            ))}
          </motion.div>
        )}
      </AnimatePresence>
    </header>
  )
}
