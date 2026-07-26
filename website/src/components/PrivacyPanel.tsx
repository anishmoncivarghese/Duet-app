import { motion } from 'motion/react'
import { Link } from 'react-router-dom'

const claims = [
  { k: 'Accounts on our servers', v: '0' },
  { k: 'Ads & trackers', v: '0' },
  { k: 'People who can read your messages', v: '2' },
]

export default function PrivacyPanel() {
  return (
    <section id="privacy" className="relative px-4 md:px-8 py-12">
      <motion.div
        initial={{ opacity: 0, y: 28 }}
        whileInView={{ opacity: 1, y: 0 }}
        viewport={{ once: true, margin: '-80px' }}
        transition={{ duration: 0.8 }}
        className="relative max-w-6xl mx-auto rounded-[2.5rem] bg-ink text-paper overflow-hidden px-8 md:px-16 py-16 md:py-24"
      >
        {/* faint rose glow inside the dark panel */}
        <div
          aria-hidden
          className="absolute inset-0 pointer-events-none"
          style={{
            background:
              'radial-gradient(40% 50% at 80% 10%, rgba(232,93,111,0.18), transparent 70%), radial-gradient(35% 45% at 10% 90%, rgba(111,155,209,0.12), transparent 70%)',
          }}
        />

        <div className="relative grid lg:grid-cols-2 gap-12 items-center">
          <div>
            <p className="text-xs uppercase tracking-[0.35em] text-paper/40 mb-5">Privacy, by architecture</p>
            <h2 className="font-display font-light text-4xl md:text-6xl leading-[1.04] tracking-tight">
              We built an app
              <br />
              we <em className="text-rose">cannot</em> read.
            </h2>
            <p className="mt-7 text-paper/70 leading-relaxed max-w-md">
              MyDuet has no servers and no accounts. Everything you share lives in
              your own iCloud, end-to-end encrypted with keys that exist only on
              your two iPhones. Your journal, your cycle, your fights and
              your make-ups — none of it ever passes through us, because there is
              no "us" to pass through.
            </p>
            <div className="flex flex-wrap gap-3 mt-9">
              <Link
                to="/security"
                className="inline-flex items-center gap-2 text-sm bg-paper text-ink rounded-full px-6 py-3 hover:scale-[1.03] transition-transform"
              >
                How it works, in detail →
              </Link>
              <Link
                to="/privacy"
                className="inline-flex items-center gap-2 text-sm text-paper/80 border border-paper/25 rounded-full px-6 py-3 hover:bg-paper hover:text-ink transition-colors"
              >
                Privacy policy
              </Link>
            </div>
          </div>

          <div className="grid gap-4">
            {claims.map((c, i) => (
              <motion.div
                key={c.k}
                initial={{ opacity: 0, x: 24 }}
                whileInView={{ opacity: 1, x: 0 }}
                viewport={{ once: true }}
                transition={{ duration: 0.6, delay: 0.15 + i * 0.12 }}
                className="flex items-baseline justify-between gap-6 border-b border-paper/15 pb-5"
              >
                <span className="text-sm text-paper/60">{c.k}</span>
                <span className="font-display text-6xl md:text-7xl text-paper">{c.v}</span>
              </motion.div>
            ))}
            <p className="text-xs text-paper/40 pt-2">
              Apple's privacy label for MyDuet: "Data Not Collected."
            </p>
          </div>
        </div>
      </motion.div>
    </section>
  )
}
