import { motion } from 'motion/react'

type Feature = {
  emoji: string
  title: string
  blurb: string
  tint: string
}

const features: Feature[] = [
  { emoji: '💬', title: 'Private chat', blurb: "End-to-end encrypted messages, voice notes, and photos. Banners on the lock screen, secrets nowhere else.", tint: 'bg-rose/10' },
  { emoji: '📔', title: 'Two journals', blurb: "You each write your day — in serif, like a real diary. Read each other’s, never edit each other’s.", tint: 'bg-gold/10' },
  { emoji: '🗓️', title: 'Shared calendar', blurb: "Plans land on both phones instantly, with reminders and Apple Calendar export.", tint: 'bg-sky/10' },
  { emoji: '✅', title: 'Chores & points', blurb: "Split the housework, earn points, see who’s winning the month. Overdue tasks gently nag.", tint: 'bg-sage/10' },
  { emoji: '🛒', title: 'Shopping lists', blurb: "They add milk, you see it before you leave the store. Sorted by aisle.", tint: 'bg-rose/10' },
  { emoji: '💸', title: 'Expenses', blurb: "One household budget, both of you logging. Recurring bills handled.", tint: 'bg-sage/10' },
  { emoji: '🎁', title: 'Rewards', blurb: "Spend chore points on the little treats you both love — movie picks, a coffee run, who picks dinner.", tint: 'bg-gold/10' },
  { emoji: '📜', title: 'House rules', blurb: "Propose, counter, agree — your little constitution, version-controlled.", tint: 'bg-sky/10' },
  { emoji: '⚡', title: 'Friction log', blurb: "When you fight, each writes their side. Patterns appear. Repair gets easier.", tint: 'bg-rose/10' },
  { emoji: '🌸', title: 'Period tracker', blurb: "Cycle tracking with caring partner awareness — encrypted, and only ever yours.", tint: 'bg-blush' },
  { emoji: '👟', title: 'Step counter', blurb: "Daily steps from HealthKit, side by side. Walk together, even apart.", tint: 'bg-sage/10' },
  { emoji: '📍', title: 'Find each other', blurb: "Live location between the two of you — through your iCloud, never our servers.", tint: 'bg-sky/10' },
]

export default function Features() {
  return (
    <section id="features" className="relative max-w-6xl mx-auto px-6 md:px-10 py-24 md:py-32">
      <motion.div
        initial={{ opacity: 0, y: 16 }}
        whileInView={{ opacity: 1, y: 0 }}
        viewport={{ once: true, margin: '-80px' }}
        transition={{ duration: 0.7 }}
        className="max-w-2xl mb-14"
      >
        <p className="text-xs uppercase tracking-[0.35em] text-ink-faint mb-4">Everything, for two</p>
        <h2 className="font-display font-light text-4xl md:text-6xl leading-[1.05] tracking-tight">
          Twelve rooms in <em className="text-rose">your</em> house.
        </h2>
        <p className="mt-5 text-ink-soft leading-relaxed">
          Every feature works solo from day one — and the moment you pair, everything
          you’ve added comes with you.
        </p>
      </motion.div>

      <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 gap-4">
        {features.map((f, i) => (
          <motion.div
            key={f.title}
            initial={{ opacity: 0, y: 22 }}
            whileInView={{ opacity: 1, y: 0 }}
            viewport={{ once: true, margin: '-40px' }}
            transition={{ duration: 0.55, delay: (i % 3) * 0.08 }}
            className="group rounded-3xl bg-white/55 border border-ink/[0.06] p-7 backdrop-blur-sm hover:bg-white/80 hover:-translate-y-1 transition-all duration-300 shadow-[0_10px_30px_-20px_rgba(34,28,25,0.25)]"
          >
            <div className={`w-12 h-12 rounded-2xl ${f.tint} grid place-items-center text-[22px] mb-5`}>
              <span aria-hidden>{f.emoji}</span>
            </div>
            <h3 className="font-display text-xl mb-2">{f.title}</h3>
            <p className="text-sm text-ink-soft leading-relaxed">{f.blurb}</p>
          </motion.div>
        ))}
      </div>
    </section>
  )
}
