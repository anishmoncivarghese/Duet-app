import { useState } from 'react'
import { motion, AnimatePresence } from 'motion/react'

export const faqs = [
  {
    q: 'Is MyDuet free?',
    a: "MyDuet is free on the App Store. If that ever changes, the people already using it will be the last to be surprised.",
  },
  {
    q: 'How does pairing work?',
    a: "One of you shows a QR code, the other scans it. Your phones exchange encryption keys directly during that handshake — no account, no phone number, no email. Just the two devices agreeing to trust each other.",
  },
  {
    q: 'Where is our data stored?',
    a: "In your own iCloud — the same private storage your photos use. MyDuet has no servers of its own. Messages and journals are end-to-end encrypted on top of that, so even Apple sees only ciphertext.",
  },
  {
    q: 'Can anyone else see what we share?',
    a: "No. The encryption keys exist only on your two iPhones. We can't read your data, and neither can anyone else — there's nothing to subpoena, leak, or sell.",
  },
  {
    q: 'Can I use it without a partner?',
    a: "Yes — everything except chat and a few two-person features works solo from day one. When you pair later, everything you've created comes with you automatically.",
  },
  {
    q: 'What happens if we unpair?',
    a: "A standard unpair gives you 30 days to change your mind with everything intact. A permanent unpair deletes your shared history from iCloud — irreversibly, which is exactly how a breakup should work.",
  },
  {
    q: 'Is there an Android version?',
    a: "Not yet. MyDuet is built natively for iPhone (iOS 26+), and both partners need an iPhone. Android is on the someday-list — tell us if you need it and we'll count the votes.",
  },
  {
    q: 'Does the period tracker share my data?',
    a: "Only with your partner, only if you turn sharing on, and only encrypted. Cycle data never leaves the two phones' shared iCloud zone, and there are no analytics anywhere in the app.",
  },
]

export default function FAQ() {
  const [openIdx, setOpenIdx] = useState<number | null>(0)
  return (
    <section id="faq" className="max-w-3xl mx-auto px-6 md:px-10 py-24 md:py-32">
      <motion.h2
        initial={{ opacity: 0, y: 16 }}
        whileInView={{ opacity: 1, y: 0 }}
        viewport={{ once: true, margin: '-80px' }}
        transition={{ duration: 0.7 }}
        className="font-display font-light text-4xl md:text-5xl tracking-tight mb-12"
      >
        Asked, <em className="text-rose">answered.</em>
      </motion.h2>

      <div className="divide-y divide-ink/10">
        {faqs.map((f, i) => {
          const open = openIdx === i
          return (
            <div key={f.q}>
              <button
                onClick={() => setOpenIdx(open ? null : i)}
                className="w-full flex items-center justify-between gap-6 py-6 text-left group"
              >
                <span className="font-display text-lg md:text-xl text-ink group-hover:text-rose transition-colors">
                  {f.q}
                </span>
                <span
                  className={`shrink-0 w-8 h-8 grid place-items-center rounded-full border border-ink/15 text-ink-soft transition-transform duration-300 ${open ? 'rotate-45' : ''}`}
                  aria-hidden
                >
                  +
                </span>
              </button>
              <AnimatePresence initial={false}>
                {open && (
                  <motion.div
                    initial={{ height: 0, opacity: 0 }}
                    animate={{ height: 'auto', opacity: 1 }}
                    exit={{ height: 0, opacity: 0 }}
                    transition={{ duration: 0.3 }}
                    className="overflow-hidden"
                  >
                    <p className="pb-7 pr-14 text-ink-soft leading-relaxed text-[15px]">{f.a}</p>
                  </motion.div>
                )}
              </AnimatePresence>
            </div>
          )
        })}
      </div>
    </section>
  )
}
