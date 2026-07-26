import { motion } from 'motion/react'
import { Link } from 'react-router-dom'
import Navbar from '../components/Navbar'
import Footer from '../components/Footer'
import { DuetMark } from '../components/Navbar'

const dataMap = [
  { what: 'Messages, voice notes, photos', where: 'Your shared iCloud zone', extra: 'End-to-end encrypted', who: 'You two' },
  { what: 'Journal entries & moods', where: 'Your shared iCloud zone', extra: 'End-to-end encrypted', who: 'You two' },
  { what: 'Period & cycle data', where: 'Your shared iCloud zone', extra: 'End-to-end encrypted · sharing optional', who: 'You (+ partner if you choose)' },
  { what: 'House rules & friction notes', where: 'Your shared iCloud zone', extra: 'End-to-end encrypted', who: 'You two' },
  { what: 'Calendar, chores, lists, expenses, rewards', where: 'Your shared iCloud zone', extra: 'iCloud-encrypted', who: 'You two' },
  { what: 'Step counts', where: 'Read from HealthKit → your shared iCloud zone', extra: 'Read-only, never written back', who: 'You two' },
  { what: 'Live location', where: 'Your shared iCloud zone', extra: 'Only while you keep it on', who: 'You two' },
  { what: 'Anything at all', where: 'Our servers', extra: 'We don’t have servers', who: 'No one' },
]

const reveal = {
  initial: { opacity: 0, y: 18 },
  whileInView: { opacity: 1, y: 0 },
  viewport: { once: true, margin: '-60px' },
  transition: { duration: 0.65 },
} as const

export default function Security() {
  return (
    <div className="min-h-screen bg-paper">
      <Navbar />
      <main className="pt-36 pb-24">
        {/* Header */}
        <div className="max-w-4xl mx-auto px-6 md:px-10 mb-20">
          <motion.p {...reveal} className="text-xs uppercase tracking-[0.35em] text-ink-faint mb-4">
            The long version
          </motion.p>
          <motion.h1
            {...reveal}
            className="font-display font-light text-5xl md:text-7xl leading-[1.02] tracking-tight"
          >
            How your world
            <br />
            <em className="text-rose">stays yours.</em>
          </motion.h1>
          <motion.p {...reveal} className="mt-7 text-lg text-ink-soft leading-relaxed max-w-2xl">
            Most apps ask you to trust their promises. MyDuet is built so you
            don't have to trust ours — the architecture itself makes snooping
            impossible. Here is exactly how, in plain language.
          </motion.p>
        </div>

        {/* The three-box architecture */}
        <div className="max-w-5xl mx-auto px-6 md:px-10 mb-24">
          <motion.div {...reveal} className="grid md:grid-cols-3 gap-4 items-stretch">
            {[
              { title: 'Your iPhone', body: 'Holds your encryption keys. Encrypts everything before it leaves the device.', tint: 'border-rose/30' },
              { title: 'Your iCloud', body: 'The only storage there is. A private shared zone that exactly two Apple accounts can open.', tint: 'border-gold/40' },
              { title: "Your partner's iPhone", body: 'Holds the matching keys. The only other place on Earth your data can be decrypted.', tint: 'border-sky/30' },
            ].map((b) => (
              <div key={b.title} className={`rounded-3xl bg-white/60 border-2 ${b.tint} p-7`}>
                <h3 className="font-display text-xl mb-2">{b.title}</h3>
                <p className="text-sm text-ink-soft leading-relaxed">{b.body}</p>
              </div>
            ))}
          </motion.div>
          <motion.div {...reveal} className="mt-4 rounded-3xl border-2 border-dashed border-ink/15 p-7 text-center">
            <h3 className="font-display text-xl mb-1 text-ink-faint line-through decoration-rose/60">Our servers</h3>
            <p className="text-sm text-ink-faint">This box does not exist. That's the whole trick.</p>
          </motion.div>
        </div>

        {/* Narrative sections */}
        <div className="max-w-3xl mx-auto px-6 md:px-10 space-y-20">
          <motion.section {...reveal}>
            <h2 className="font-display text-3xl md:text-4xl mb-5">The handshake is the signup.</h2>
            <div className="space-y-4 text-ink-soft leading-relaxed">
              <p>
                When you pair, one phone shows a QR code and the other scans it.
                In that moment, each iPhone generates a key pair and the two
                devices agree on a shared secret — directly, device to device,
                using the same kind of cryptography (Curve25519 key agreement)
                that secures Signal and iMessage.
              </p>
              <p>
                There is no username, no password, no email, no phone number. We
                couldn't look you up in our database, because there is no
                database and there is no "you" record anywhere.
              </p>
            </div>
          </motion.section>

          <motion.section {...reveal}>
            <h2 className="font-display text-3xl md:text-4xl mb-5">Two locks on every door.</h2>
            <div className="space-y-4 text-ink-soft leading-relaxed">
              <p>
                <strong className="text-ink">Lock one — iCloud.</strong> Everything MyDuet stores lives
                in your own iCloud account, encrypted by Apple in transit and at
                rest, inside a private shared zone that only your two Apple IDs
                can access. The same protection as your photo library.
              </p>
              <p>
                <strong className="text-ink">Lock two — end-to-end encryption.</strong> The most intimate
                content — messages, journals, cycle data, rules, friction notes —
                is additionally sealed on your device with keys that exist only
                on your two iPhones (ChaCha20-Poly1305, an industry-standard
                authenticated cipher). Even if someone could open your iCloud,
                they would find ciphertext.
              </p>
              <p>
                Lock-screen message previews are decrypted on your phone, by your
                phone — the notification system never sees plaintext either.
              </p>
            </div>
          </motion.section>

          <motion.section {...reveal}>
            <h2 className="font-display text-3xl md:text-4xl mb-5">What we can see.</h2>
            <div className="rounded-3xl bg-white/60 border border-ink/[0.07] p-10 text-center">
              <DuetMark size={40} />
              <p className="mt-4 font-display text-2xl text-ink-faint italic">This space intentionally left blank.</p>
              <p className="mt-3 text-sm text-ink-soft max-w-md mx-auto leading-relaxed">
                No analytics, no crash-tracking SDKs, no advertising identifiers,
                no third-party code at all. We can't see that you opened the app.
                We can't even see that you exist.
              </p>
            </div>
          </motion.section>

          {/* Data map table */}
          <motion.section {...reveal}>
            <h2 className="font-display text-3xl md:text-4xl mb-7">Every kind of data, mapped.</h2>
            <div className="rounded-3xl overflow-hidden border border-ink/10 bg-white/60">
              {dataMap.map((r, i) => (
                <div
                  key={r.what}
                  className={`grid sm:grid-cols-[1.2fr_1fr_0.8fr] gap-2 sm:gap-6 px-6 py-4 text-sm ${i < dataMap.length - 1 ? 'border-b border-ink/[0.06]' : ''} ${i === dataMap.length - 1 ? 'bg-blush/40' : ''}`}
                >
                  <div className="text-ink font-medium">{r.what}</div>
                  <div className="text-ink-soft">
                    {r.where}
                    <span className="block text-[12px] text-ink-faint">{r.extra}</span>
                  </div>
                  <div className="text-ink-soft sm:text-right">{r.who}</div>
                </div>
              ))}
            </div>
          </motion.section>

          <motion.section {...reveal}>
            <h2 className="font-display text-3xl md:text-4xl mb-5">Endings, handled with respect.</h2>
            <div className="space-y-4 text-ink-soft leading-relaxed">
              <p>
                <strong className="text-ink">Unpair</strong> detaches your phones and gives you 30 days to
                change your mind with everything intact — because sometimes a
                breakup isn't one.
              </p>
              <p>
                <strong className="text-ink">Unpair permanently</strong> deletes your shared history from
                iCloud, irreversibly. <strong className="text-ink">Start fresh</strong> wipes this phone.
                And because nothing was ever on our side, there is no lingering
                copy to worry about, no "request my data" form, no 90-day
                retention fine print. Gone means gone.
              </p>
            </div>
          </motion.section>

          <motion.section {...reveal} className="rounded-3xl bg-ink text-paper p-10">
            <h2 className="font-display text-2xl md:text-3xl mb-4">
              Honest questions, honest answers.
            </h2>
            <dl className="space-y-6 text-sm leading-relaxed">
              <div>
                <dt className="font-medium text-paper mb-1">Could you read my journal if you wanted to?</dt>
                <dd className="text-paper/65">No. The keys never leave your phones. This isn't a policy we follow — it's math we can't break.</dd>
              </div>
              <div>
                <dt className="font-medium text-paper mb-1">What if you get acquired, hacked, or subpoenaed?</dt>
                <dd className="text-paper/65">There is nothing to acquire, hack, or hand over. Your data was never in our possession.</dd>
              </div>
              <div>
                <dt className="font-medium text-paper mb-1">What does Apple see?</dt>
                <dd className="text-paper/65">Encrypted iCloud records, like for any app — and for messages, journals, and cycle data, only ciphertext on top of that. Apple's handling is covered by Apple's own privacy policy.</dd>
              </div>
              <div>
                <dt className="font-medium text-paper mb-1">What's the catch?</dt>
                <dd className="text-paper/65">If you lose both phones and your iCloud, no one — including us — can recover your data. Privacy this real cuts both ways.</dd>
              </div>
            </dl>
          </motion.section>

          <motion.div {...reveal} className="flex flex-col sm:flex-row gap-4 items-center justify-between">
            <Link
              to="/privacy"
              className="inline-flex items-center gap-2 bg-ink text-paper rounded-full px-7 py-3.5 text-sm hover:scale-[1.03] transition-transform"
            >
              Read the formal privacy policy →
            </Link>
            <Link to="/" className="text-sm text-ink-soft hover:text-ink transition-colors">
              ← Back to myduet.app
            </Link>
          </motion.div>
        </div>
      </main>
      <Footer />
    </div>
  )
}
