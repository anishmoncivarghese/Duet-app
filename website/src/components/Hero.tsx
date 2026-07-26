import { motion } from 'motion/react'

const rise = (delay = 0) => ({
  initial: { opacity: 0, y: 18 },
  animate: { opacity: 1, y: 0 },
  transition: { duration: 0.8, delay, ease: [0.22, 1, 0.36, 1] as const },
})

export default function Hero() {
  return (
    <section className="relative min-h-screen flex flex-col items-center justify-center overflow-hidden px-6 pt-28 pb-20">
      {/* Blush atmosphere */}
      <div
        aria-hidden
        className="absolute inset-0 pointer-events-none"
        style={{
          background:
            'radial-gradient(55% 45% at 28% 30%, rgba(232,93,111,0.13), transparent 70%), radial-gradient(45% 40% at 74% 62%, rgba(111,155,209,0.10), transparent 70%), radial-gradient(35% 30% at 60% 20%, rgba(217,164,64,0.08), transparent 70%)',
        }}
      />

      {/* The two rings, drifting toward each other forever */}
      <div aria-hidden className="absolute inset-x-0 top-[16%] flex justify-center pointer-events-none">
        <div className="relative w-[min(78vw,560px)] aspect-[2/1]">
          <div className="ring-left absolute left-0 top-0 w-[58%] aspect-square rounded-[34%] border-[14px] border-rose/25" />
          <div className="ring-right absolute right-0 top-0 w-[58%] aspect-square rounded-[34%] border-[14px] border-sky/20" />
        </div>
      </div>

      <div className="relative z-10 max-w-4xl mx-auto text-center">
        <motion.p
          {...rise(0)}
          className="text-xs uppercase tracking-[0.35em] text-ink-faint mb-7"
        >
          For iPhone · Built for two
        </motion.p>

        <motion.h1
          {...rise(0.08)}
          className="font-display font-light text-[2.9rem] sm:text-7xl md:text-[5.4rem] leading-[1.02] tracking-[-0.02em] text-ink"
        >
          One quiet little world,
          <br />
          <em className="text-rose font-normal">just for the two of you.</em>
        </motion.h1>

        <motion.p
          {...rise(0.18)}
          className="mt-8 text-base sm:text-lg text-ink-soft max-w-2xl mx-auto leading-relaxed"
        >
          Messages, journals, chores, plans, and every small promise you share —
          end-to-end encrypted, living in your own iCloud. No accounts. No ads.
          No one in between.
        </motion.p>

        <motion.div {...rise(0.28)} className="mt-11 flex flex-col sm:flex-row items-center justify-center gap-4">
          <a
            id="download"
            href="https://apps.apple.com/in/app/myduet/id6763341973"
            target="_blank"
            rel="noopener noreferrer"
            className="inline-flex items-center gap-3 bg-ink text-paper rounded-full px-9 py-4 text-base hover:scale-[1.03] transition-transform shadow-[0_18px_40px_-18px_rgba(34,28,25,0.5)]"
          >
            <AppleGlyph />
            Download on the App&nbsp;Store
          </a>
          <a
            href="#features"
            className="text-sm text-ink-soft underline decoration-ink/20 underline-offset-4 hover:text-ink transition-colors"
          >
            See what's inside ↓
          </a>
        </motion.div>
      </div>

      {/* Edge anchors */}
      <div className="absolute bottom-6 left-6 text-[11px] tracking-[0.25em] uppercase text-ink-faint">
        myduet.app
      </div>
      <div className="absolute bottom-6 right-6 text-[11px] tracking-[0.25em] uppercase text-ink-faint">
        made by a couple, for couples
      </div>
    </section>
  )
}

function AppleGlyph() {
  return (
    <svg width="16" height="19" viewBox="0 0 16 19" fill="currentColor" aria-hidden>
      <path d="M13.1 10.1c0-2.3 1.9-3.4 2-3.5-1.1-1.6-2.8-1.8-3.4-1.8-1.4-.1-2.8.8-3.5.8-.7 0-1.9-.8-3.1-.8C3.5 4.8 2 5.7 1.2 7.1c-1.7 2.9-.4 7.2 1.2 9.5.8 1.1 1.7 2.4 2.9 2.4 1.2 0 1.6-.8 3.1-.8 1.4 0 1.8.8 3.1.8 1.3 0 2.1-1.2 2.9-2.3.9-1.3 1.3-2.6 1.3-2.7 0 0-2.5-1-2.6-3.9zM10.8 2.9c.6-.8 1.1-1.9 1-3-.9 0-2.1.6-2.7 1.4-.6.7-1.2 1.9-1 2.9 1 .1 2-.5 2.7-1.3z" />
    </svg>
  )
}
