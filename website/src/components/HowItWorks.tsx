import { motion } from 'motion/react'

const steps = [
  {
    n: '01',
    title: 'Download MyDuet',
    body: "Start solo right away — journal, chores, lists, everything works from the first minute. No account to create, ever.",
  },
  {
    n: '02',
    title: 'Pair with a QR code',
    body: "One of you shows a code, the other scans it. Your phones exchange encryption keys directly — that handshake is the only signup there is.",
  },
  {
    n: '03',
    title: 'Your world syncs itself',
    body: "Everything either of you adds appears on both phones — including everything you did before pairing. Encrypted in your iCloud the whole way.",
  },
]

export default function HowItWorks() {
  return (
    <section id="how" className="relative max-w-6xl mx-auto px-6 md:px-10 py-24 md:py-28">
      <motion.h2
        initial={{ opacity: 0, y: 16 }}
        whileInView={{ opacity: 1, y: 0 }}
        viewport={{ once: true, margin: '-80px' }}
        transition={{ duration: 0.7 }}
        className="font-display font-light text-4xl md:text-6xl leading-[1.05] tracking-tight max-w-2xl mb-16"
      >
        No signup. <em className="text-rose">A handshake.</em>
      </motion.h2>

      <div className="grid md:grid-cols-3 gap-10 md:gap-8">
        {steps.map((s, i) => (
          <motion.div
            key={s.n}
            initial={{ opacity: 0, y: 22 }}
            whileInView={{ opacity: 1, y: 0 }}
            viewport={{ once: true, margin: '-60px' }}
            transition={{ duration: 0.6, delay: i * 0.12 }}
            className="relative"
          >
            <div className="font-display text-[5.5rem] leading-none text-ink/[0.07] select-none">
              {s.n}
            </div>
            <h3 className="font-display text-2xl -mt-8 mb-3">{s.title}</h3>
            <p className="text-sm text-ink-soft leading-relaxed max-w-xs">{s.body}</p>
          </motion.div>
        ))}
      </div>
    </section>
  )
}
