import { Link } from 'react-router-dom'
import Navbar from '../components/Navbar'
import Footer from '../components/Footer'

function Section({ title, children }: { title: string; children: React.ReactNode }) {
  return (
    <section className="mb-12">
      <h2 className="font-display text-2xl md:text-3xl mb-4">{title}</h2>
      <div className="text-[15px] text-ink-soft leading-relaxed space-y-4">{children}</div>
    </section>
  )
}

export default function PrivacyPolicy() {
  return (
    <div className="min-h-screen bg-paper">
      <Navbar />
      <main className="max-w-3xl mx-auto px-6 md:px-10 pt-36 pb-24">
        <p className="text-xs uppercase tracking-[0.35em] text-ink-faint mb-4">Effective June 2026</p>
        <h1 className="font-display font-light text-5xl md:text-6xl tracking-tight mb-6">
          Privacy <em className="text-rose">policy.</em>
        </h1>
        <p className="text-ink-soft leading-relaxed mb-14 text-lg">
          The short version: MyDuet collects nothing. We have no servers, no
          accounts, and no analytics. Your data lives in your own iCloud,
          end-to-end encrypted, readable by you and your partner — no one else,
          including us.
        </p>

        <Section title="Who we are">
          <p>
            MyDuet ("the app") is an iOS application for two paired partners,
            published by the developer of MyDuet. Contact:{' '}
            <a href="mailto:support@myduet.app" className="text-rose underline underline-offset-2">support@myduet.app</a>.
          </p>
        </Section>

        <Section title="What we collect">
          <p>
            <strong className="text-ink">Nothing.</strong> MyDuet has no developer-operated servers and no
            account system. We do not collect, receive, store, sell, or share any
            personal data. The app contains no analytics, no advertising SDKs, and
            no third-party trackers of any kind. Apple's App Store privacy label
            for MyDuet is "Data Not Collected."
          </p>
        </Section>

        <Section title="Where your data lives">
          <p>
            Everything you create in MyDuet — messages, journal entries, calendar
            events, chores, shopping lists, expenses, rewards, rules, friction
            logs, cycle data, step counts, and location — is stored in{' '}
            <strong className="text-ink">your own iCloud account</strong> using Apple's CloudKit, and
            synced directly between your iPhone and your partner's iPhone through
            a private shared zone that only your two Apple accounts can access.
          </p>
          <p>
            Apple's handling of iCloud data is governed by{' '}
            <a href="https://www.apple.com/legal/privacy/" className="text-rose underline underline-offset-2" target="_blank" rel="noreferrer">Apple's privacy policy</a>.
          </p>
        </Section>

        <Section title="End-to-end encryption">
          <p>
            Messages, journal entries, rules, friction notes, and cycle data are
            additionally end-to-end encrypted by MyDuet before they are written to
            iCloud. The encryption keys are generated on your devices during
            pairing and never leave them. Neither we nor Apple can read this
            content.
          </p>
        </Section>

        <Section title="Sensitive data, specifically">
          <p>
            <strong className="text-ink">Health (steps):</strong> with your permission, MyDuet reads your
            step count from Apple HealthKit to show daily progress and award
            points. It is shared only with your paired partner, via your iCloud.
            MyDuet never writes to HealthKit and never uses health data for any
            other purpose.
          </p>
          <p>
            <strong className="text-ink">Cycle tracking:</strong> period data is encrypted end-to-end, shared
            with your partner only if you enable sharing, and never used for
            anything else. There is nothing to sell and no one to sell it to.
          </p>
          <p>
            <strong className="text-ink">Location:</strong> if you enable partner finding, your location is
            shared with your partner through your iCloud. It is visible only to
            your partner and is never available to us.
          </p>
        </Section>

        <Section title="Deleting your data">
          <p>
            You are in full control. "Unpair" detaches your devices with a 30-day
            recovery window. "Unpair permanently" and "Start fresh — delete my
            data" erase your shared history from iCloud and from the device,
            irreversibly. Deleting the app and removing its iCloud data in
            Settings achieves the same from Apple's side. There is no copy with
            us to delete, because we never had one.
          </p>
        </Section>

        <Section title="Children">
          <p>MyDuet is intended for adults and is rated accordingly on the App Store.</p>
        </Section>

        <Section title="Changes to this policy">
          <p>
            If we ever change how MyDuet handles data, we will update this page
            and the app's App Store listing before the change takes effect. Given
            the architecture — no servers, no accounts — meaningful changes would
            require a redesign you would notice.
          </p>
        </Section>

        <div className="flex flex-col sm:flex-row gap-4 sm:items-center">
          <Link
            to="/security"
            className="inline-flex items-center gap-2 bg-ink text-paper rounded-full px-7 py-3.5 text-sm hover:scale-[1.03] transition-transform self-start"
          >
            Want the deep dive? How privacy works →
          </Link>
          <Link to="/" className="inline-flex items-center gap-2 text-sm text-ink-soft hover:text-ink transition-colors">
            ← Back to myduet.app
          </Link>
        </div>
      </main>
      <Footer />
    </div>
  )
}
