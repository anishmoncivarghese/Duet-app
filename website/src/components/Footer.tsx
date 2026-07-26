import { Link } from 'react-router-dom'
import { DuetMark } from './Navbar'

export default function Footer() {
  return (
    <footer className="border-t border-ink/10">
      <div className="max-w-6xl mx-auto px-6 md:px-10 py-14 flex flex-col md:flex-row items-start md:items-end justify-between gap-10">
        <div>
          <div className="flex items-center gap-2.5 mb-4">
            <DuetMark />
            <span className="font-display text-2xl tracking-tight">MyDuet</span>
          </div>
          <p className="text-sm text-ink-soft max-w-xs leading-relaxed">
            One quiet little world, just for the two of you. Built for iPhone,
            stored in your iCloud, readable by exactly two people.
          </p>
        </div>

        <div className="flex flex-col sm:flex-row gap-10 sm:gap-16 text-sm">
          <div className="flex flex-col gap-2.5">
            <span className="text-xs uppercase tracking-[0.25em] text-ink-faint mb-1">Explore</span>
            <a href="/#features" className="text-ink-soft hover:text-ink transition-colors">Features</a>
            <a href="/#how" className="text-ink-soft hover:text-ink transition-colors">How it works</a>
            <a href="/#faq" className="text-ink-soft hover:text-ink transition-colors">Questions</a>
          </div>
          <div className="flex flex-col gap-2.5">
            <span className="text-xs uppercase tracking-[0.25em] text-ink-faint mb-1">Trust</span>
            <Link to="/security" className="text-ink-soft hover:text-ink transition-colors">How privacy works</Link>
            <Link to="/privacy" className="text-ink-soft hover:text-ink transition-colors">Privacy policy</Link>
            <a href="mailto:support@myduet.app" className="text-ink-soft hover:text-ink transition-colors">support@myduet.app</a>
          </div>
        </div>
      </div>
      <div className="max-w-6xl mx-auto px-6 md:px-10 pb-8 flex items-center justify-between text-[11px] text-ink-faint tracking-wide">
        <span>© {new Date().getFullYear()} MyDuet · myduet.app</span>
        <span>made with exactly two people in mind</span>
      </div>
    </footer>
  )
}
