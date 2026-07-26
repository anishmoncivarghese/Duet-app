import Navbar from './components/Navbar'
import Hero from './components/Hero'
import Features from './components/Features'
import PrivacyPanel from './components/PrivacyPanel'
import HowItWorks from './components/HowItWorks'
import FAQ from './components/FAQ'
import Footer from './components/Footer'
import ChatWidget from './components/ChatWidget'

export default function App() {
  return (
    <div className="min-h-screen bg-paper">
      <Navbar />
      <main>
        <Hero />
        <Features />
        <HowItWorks />
        <PrivacyPanel />
        <FAQ />
      </main>
      <Footer />
      <ChatWidget />
    </div>
  )
}
