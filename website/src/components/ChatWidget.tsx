import { useEffect, useRef, useState } from 'react'
import { motion, AnimatePresence } from 'motion/react'
import { faqs } from './FAQ'

type Msg = { from: 'bot' | 'user'; text: string }

/**
 * Scripted concierge — no backend, no API keys, instant answers.
 * Matches keywords against the FAQ corpus plus a few extra intents.
 * Honest by design: when it doesn't know, it hands off to email.
 */
const extras: { keys: string[]; a: string }[] = [
  { keys: ['hi', 'hello', 'hey'], a: 'Hello! Ask me anything about MyDuet — pairing, privacy, features, pricing…' },
  { keys: ['price', 'cost', 'free', 'subscription', 'pay'], a: faqs[0].a },
  { keys: ['pair', 'qr', 'connect', 'link', 'invite'], a: faqs[1].a },
  { keys: ['store', 'stored', 'icloud', 'server', 'cloud', 'data'], a: faqs[2].a },
  { keys: ['privacy', 'private', 'encrypt', 'secure', 'read', 'see'], a: faqs[3].a },
  { keys: ['solo', 'single', 'alone', 'without partner', 'myself'], a: faqs[4].a },
  { keys: ['unpair', 'break', 'divorce', 'separate', 'delete'], a: faqs[5].a },
  { keys: ['android', 'samsung', 'pixel', 'google'], a: faqs[6].a },
  { keys: ['period', 'cycle', 'health'], a: faqs[7].a },
  { keys: ['download', 'app store', 'install', 'when', 'launch', 'release'], a: "MyDuet is live on the App Store — search \"MyDuet\" or tap Download at the top of this page." },
  { keys: ['feature', 'what can', 'what does', 'do'], a: 'Twelve things, all built for two: private chat, dual journals, shared calendar, chores with points, shopping lists, expenses, rewards, house rules, a friction log, period tracking, step counting, and finding each other. Scroll up to Features for the tour.' },
  { keys: ['chat', 'message', 'notification'], a: 'Messages are end-to-end encrypted with banners on the lock screen — sender name and text, just like you expect, readable by exactly two phones.' },
]

const quickChips = ['Is it private?', 'How does pairing work?', 'Is it free?', 'When can I download it?']

function answer(input: string): string {
  const q = input.toLowerCase()
  let best: { score: number; a: string } = { score: 0, a: '' }
  for (const e of extras) {
    const score = e.keys.filter((k) => q.includes(k)).length
    if (score > best.score) best = { score, a: e.a }
  }
  if (best.score > 0) return best.a
  return "I'm a simple concierge, and that one's beyond me! Email support@myduet.app and a human (one of the two people who made this) will answer."
}

/** The bot's face: the two Duet rings in a blush circle. */
function BotAvatar({ size = 30 }: { size?: number }) {
  return (
    <div
      className="shrink-0 rounded-full bg-blush grid place-items-center border border-rose/20"
      style={{ width: size, height: size }}
      aria-hidden
    >
      <svg width={size * 0.58} height={size * 0.36} viewBox="0 0 100 62" fill="none">
        <circle cx="31" cy="31" r="25" stroke="#d34659" strokeWidth="11" />
        <circle cx="69" cy="31" r="25" stroke="#d34659" strokeWidth="11" opacity="0.5" />
      </svg>
    </div>
  )
}

function TypingDots() {
  return (
    <div className="flex items-end gap-2">
      <BotAvatar />
      <div className="bg-paper-deep rounded-2xl rounded-bl-md px-4 py-3 flex gap-1.5">
        {[0, 1, 2].map((i) => (
          <motion.span
            key={i}
            className="w-1.5 h-1.5 rounded-full bg-ink-faint"
            animate={{ y: [0, -4, 0] }}
            transition={{ duration: 0.9, repeat: Infinity, delay: i * 0.15 }}
          />
        ))}
      </div>
    </div>
  )
}

export default function ChatWidget() {
  const [open, setOpen] = useState(false)
  const [typing, setTyping] = useState(false)
  const [msgs, setMsgs] = useState<Msg[]>([
    { from: 'bot', text: 'Hi — I answer questions about MyDuet, instantly and privately. Try one of these, or ask your own:' },
  ])
  const [input, setInput] = useState('')
  const scrollRef = useRef<HTMLDivElement>(null)
  const showChips = msgs.length <= 1

  useEffect(() => {
    scrollRef.current?.scrollTo({ top: scrollRef.current.scrollHeight, behavior: 'smooth' })
  }, [msgs, typing, open])

  function send(raw?: string) {
    const text = (raw ?? input).trim()
    if (!text || typing) return
    setInput('')
    setMsgs((m) => [...m, { from: 'user', text }])
    setTyping(true)
    window.setTimeout(() => {
      setTyping(false)
      setMsgs((m) => [...m, { from: 'bot', text: answer(text) }])
    }, 750)
  }

  return (
    <>
      {/* Launcher: the rings, breathing */}
      <motion.button
        onClick={() => setOpen(!open)}
        aria-label={open ? 'Close chat' : 'Ask a question'}
        whileHover={{ scale: 1.06 }}
        whileTap={{ scale: 0.95 }}
        className="fixed bottom-5 right-5 z-50 w-14 h-14 rounded-full bg-ink text-paper shadow-[0_18px_40px_-12px_rgba(34,28,25,0.55)] grid place-items-center"
      >
        <AnimatePresence mode="wait" initial={false}>
          {open ? (
            <motion.span
              key="x"
              initial={{ rotate: -90, opacity: 0 }}
              animate={{ rotate: 0, opacity: 1 }}
              exit={{ rotate: 90, opacity: 0 }}
              transition={{ duration: 0.18 }}
              className="text-2xl leading-none font-light"
              aria-hidden
            >
              ×
            </motion.span>
          ) : (
            <motion.svg
              key="rings"
              initial={{ scale: 0.6, opacity: 0 }}
              animate={{ scale: 1, opacity: 1 }}
              exit={{ scale: 0.6, opacity: 0 }}
              transition={{ duration: 0.18 }}
              width="30"
              height="19"
              viewBox="0 0 100 62"
              fill="none"
              aria-hidden
            >
              <circle cx="31" cy="31" r="25" stroke="currentColor" strokeWidth="10" />
              <circle cx="69" cy="31" r="25" stroke="currentColor" strokeWidth="10" opacity="0.55" />
            </motion.svg>
          )}
        </AnimatePresence>
        {!open && (
          <span className="absolute -top-0.5 -right-0.5 w-3.5 h-3.5 rounded-full bg-rose border-2 border-paper" aria-hidden />
        )}
      </motion.button>

      <AnimatePresence>
        {open && (
          <motion.div
            initial={{ opacity: 0, y: 24, scale: 0.97 }}
            animate={{ opacity: 1, y: 0, scale: 1 }}
            exit={{ opacity: 0, y: 24, scale: 0.97 }}
            transition={{ duration: 0.25 }}
            className="fixed bottom-24 right-5 z-50 w-[min(92vw,390px)] rounded-[1.75rem] bg-white/92 backdrop-blur-xl border border-ink/10 shadow-2xl overflow-hidden flex flex-col"
            style={{ height: 'min(72vh, 560px)' }}
          >
            {/* Header */}
            <div className="relative px-5 py-4 bg-ink text-paper overflow-hidden">
              <div
                aria-hidden
                className="absolute inset-0 pointer-events-none"
                style={{ background: 'radial-gradient(60% 120% at 85% 0%, rgba(232,93,111,0.35), transparent 70%)' }}
              />
              <div className="relative flex items-center gap-3">
                <div className="w-10 h-10 rounded-full bg-paper/10 border border-paper/15 grid place-items-center">
                  <svg width="22" height="14" viewBox="0 0 100 62" fill="none" aria-hidden>
                    <circle cx="31" cy="31" r="25" stroke="#f7f2ec" strokeWidth="10" />
                    <circle cx="69" cy="31" r="25" stroke="#e85d6f" strokeWidth="10" />
                  </svg>
                </div>
                <div>
                  <p className="font-display text-lg leading-tight">MyDuet concierge</p>
                  <p className="text-[11px] text-paper/55 flex items-center gap-1.5">
                    <span className="w-1.5 h-1.5 rounded-full bg-sage inline-block" aria-hidden />
                    instant answers · runs in your browser, nothing logged
                  </p>
                </div>
              </div>
            </div>

            {/* Messages */}
            <div ref={scrollRef} className="flex-1 overflow-y-auto px-4 py-4 flex flex-col gap-3">
              {msgs.map((m, i) =>
                m.from === 'bot' ? (
                  <div key={i} className="flex items-end gap-2 max-w-[88%] self-start">
                    <BotAvatar />
                    <div className="bg-paper-deep text-ink rounded-2xl rounded-bl-md px-4 py-2.5 text-sm leading-relaxed">
                      {m.text}
                    </div>
                  </div>
                ) : (
                  <div
                    key={i}
                    className="max-w-[85%] self-end bg-rose text-white rounded-2xl rounded-br-md px-4 py-2.5 text-sm leading-relaxed shadow-[0_8px_20px_-10px_rgba(211,70,89,0.6)]"
                  >
                    {m.text}
                  </div>
                ),
              )}
              {typing && <TypingDots />}
              {showChips && !typing && (
                <div className="flex flex-wrap gap-2 pl-10 pt-1">
                  {quickChips.map((c) => (
                    <button
                      key={c}
                      onClick={() => send(c)}
                      className="text-[13px] text-rose-deep bg-rose/8 border border-rose/25 rounded-full px-3.5 py-1.5 hover:bg-rose hover:text-white transition-colors"
                    >
                      {c}
                    </button>
                  ))}
                </div>
              )}
            </div>

            {/* Composer */}
            <div className="p-3 border-t border-ink/8 flex items-center gap-2 bg-white/60">
              <input
                value={input}
                onChange={(e) => setInput(e.target.value)}
                onKeyDown={(e) => e.key === 'Enter' && send()}
                placeholder="Ask me anything…"
                className="flex-1 bg-paper rounded-full px-4 py-2.5 text-sm outline-none placeholder:text-ink-faint focus:ring-2 focus:ring-rose/30"
              />
              <motion.button
                onClick={() => send()}
                whileTap={{ scale: 0.9 }}
                aria-label="Send"
                className="w-10 h-10 rounded-full bg-rose text-white grid place-items-center hover:bg-rose-deep transition-colors disabled:opacity-40"
                disabled={!input.trim()}
              >
                <svg width="16" height="16" viewBox="0 0 24 24" fill="currentColor" aria-hidden>
                  <path d="M3.4 20.4l17.8-8.4c.8-.4.8-1.5 0-1.9L3.4 1.6c-.7-.3-1.4.3-1.3 1l1.2 6.8c.1.4.4.7.8.7l9.4 1.4c.3.1.3.5 0 .6l-9.4 1.4c-.4.1-.7.4-.8.8l-1.2 6.9c-.1.8.6 1.4 1.3 1.2z" />
                </svg>
              </motion.button>
            </div>
          </motion.div>
        )}
      </AnimatePresence>
    </>
  )
}
