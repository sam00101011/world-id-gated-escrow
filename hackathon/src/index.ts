import 'dotenv/config';
import { createServer } from './x402-server.js';
import { startXmtpAgent } from './xmtp-agent.js';

async function main() {
  console.log('═══════════════════════════════════════════════════');
  console.log('  ThresholdGatedDrain — Hackathon Demo');
  console.log('  World ID × x402 × XMTP × Base Sepolia');
  console.log('═══════════════════════════════════════════════════');

  // 1. Start Express server with x402 payment middleware
  const app = await createServer();
  const port = parseInt(process.env.PORT || '4021');

  app.listen(port, () => {
    console.log(`\n🌐 REST API running on http://localhost:${port}`);
    console.log(`   GET  /tasks           — List all tasks`);
    console.log(`   POST /task            — Create task (x402 payment required)`);
    console.log(`   POST /score           — Score a task (World ID verified arbiter)`);
    console.log(`   POST /verify-world-id — Verify arbiter with World ID`);
    console.log(`   GET  /                — Health check + x402 status`);
  });

  // 2. Start XMTP agent (non-blocking)
  console.log('\n📨 Starting XMTP agent...');
  startXmtpAgent().catch(err => {
    console.error('XMTP agent error:', err);
  });

  console.log('\n✅ System ready! Waiting for interactions...\n');
}

main().catch(console.error);
