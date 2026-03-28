import { useState, useEffect } from 'react';
import { getTasks, type Task } from '../lib/api';
import TaskCard from './TaskCard';
import DealReceipt from './DealReceipt';

const CATEGORIES = ['All', 'Code Review', 'Data Labeling', 'Content', 'Research'];

const MOCK_TASKS: Task[] = [
  {
    id: 'mock-001-code-review-solidity',
    description: 'Review ERC-4626 vault implementation for reentrancy and rounding vulnerabilities. Must cover all deposit/withdraw paths.',
    beneficiary: '0xAg3nt...R3v13w',
    depositor: '0xCl13nt...D3v',
    arbiter: '0xArb1t3r...001',
    amount: '50000000',
    threshold: 80,
    deadline: Math.floor(Date.now() / 1000) + 86400,
    status: 'active',
    category: 'Code Review',
  },
  {
    id: 'mock-002-data-labeling',
    description: 'Label 500 satellite images for building detection. Bounding boxes with confidence scores. COCO format output required.',
    beneficiary: '0xLab3l...B0t',
    depositor: '0xG30...Sat',
    arbiter: '0xArb1t3r...002',
    amount: '25000000',
    threshold: 90,
    deadline: Math.floor(Date.now() / 1000) + 604800,
    status: 'active',
    category: 'Data Labeling',
  },
  {
    id: 'mock-003-content-writing',
    description: 'Write a technical blog post explaining ZK proofs to developers. 2000 words, includes code examples in Circom.',
    beneficiary: '0xWr1t3r...A1',
    depositor: '0xBl0g...Pub',
    arbiter: '0xArb1t3r...003',
    amount: '15000000',
    threshold: 70,
    deadline: Math.floor(Date.now() / 1000) + 172800,
    status: 'active',
    category: 'Content',
  },
  {
    id: 'mock-004-research-defi',
    description: 'Research report on liquid restaking protocols. Compare EigenLayer, Symbiotic, Karak. Include TVL analysis and risk assessment.',
    beneficiary: '0xR3s3arch...D33p',
    depositor: '0xFund...DAO',
    arbiter: '0xArb1t3r...004',
    amount: '100000000',
    threshold: 85,
    deadline: Math.floor(Date.now() / 1000) + 432000,
    status: 'pending',
    category: 'Research',
  },
  {
    id: 'mock-005-scored-example',
    description: 'Audit Uniswap V4 hook for sandwich attack vectors. Provide PoC exploit if found.',
    beneficiary: '0xAud1t...Pr0',
    depositor: '0xUn1...Sw4p',
    arbiter: '0xArb1t3r...005',
    amount: '200000000',
    threshold: 75,
    deadline: Math.floor(Date.now() / 1000) - 3600,
    status: 'scored',
    score: 92,
    category: 'Code Review',
    txHash: '0xabc123...def',
  },
];

export default function Marketplace() {
  const [tasks, setTasks] = useState<Task[]>(MOCK_TASKS);
  const [filter, setFilter] = useState('All');
  const [selectedTask, setSelectedTask] = useState<Task | null>(null);

  useEffect(() => {
    getTasks().then((apiTasks) => {
      if (apiTasks.length > 0) {
        setTasks([...apiTasks, ...MOCK_TASKS]);
      }
    });
  }, []);

  const filtered = filter === 'All' ? tasks : tasks.filter((t) => t.category === filter);

  if (selectedTask) {
    return (
      <div className="max-w-4xl mx-auto px-4 py-8">
        <button
          onClick={() => setSelectedTask(null)}
          className="text-sm mb-4 transition-colors"
          style={{ color: 'var(--accent)' }}
        >
          ← Back to Tasks
        </button>

        <div className="rounded-xl p-6 mb-6" style={{ background: 'var(--bg-surface)', border: '1px solid var(--border-subtle)' }}>
          <h2 className="text-xl font-bold mb-2" style={{ color: 'var(--text-primary)' }}>{selectedTask.description}</h2>
          <div className="grid grid-cols-2 md:grid-cols-4 gap-4 mt-4 text-sm">
            <div>
              <div style={{ color: 'var(--text-muted)' }}>Amount</div>
              <div className="font-semibold" style={{ color: 'var(--accent)' }}>{(Number(selectedTask.amount) / 1e6).toFixed(2)} USDC</div>
            </div>
            <div>
              <div style={{ color: 'var(--text-muted)' }}>Threshold</div>
              <div style={{ color: 'var(--text-primary)' }}>{selectedTask.threshold}/100</div>
            </div>
            <div>
              <div style={{ color: 'var(--text-muted)' }}>Deadline</div>
              <div style={{ color: 'var(--text-primary)' }}>{new Date(selectedTask.deadline * 1000).toLocaleDateString()}</div>
            </div>
            <div>
              <div style={{ color: 'var(--text-muted)' }}>Arbiter</div>
              <div className="font-mono text-xs" style={{ color: 'var(--text-primary)' }}>{selectedTask.arbiter || 'TBD'}</div>
            </div>
          </div>
        </div>

        {/* Timeline */}
        <div className="rounded-xl p-6 mb-6" style={{ background: 'var(--bg-surface)', border: '1px solid var(--border-subtle)' }}>
          <h3 className="text-sm font-semibold uppercase tracking-wider mb-4" style={{ color: 'var(--text-muted)' }}>Status Timeline</h3>
          <div className="flex items-center gap-2">
            {['Pending', 'Active', 'Scored', 'Refunded'].map((step, i) => {
              const statusMap = ['pending', 'active', 'scored', 'refunded'];
              const current = statusMap.indexOf(selectedTask.status);
              const active = i <= current;
              return (
                <div key={step} className="flex items-center gap-2">
                  {i > 0 && <div className="w-8 h-0.5" style={{ background: active ? 'var(--accent)' : 'var(--bg-raised)' }} />}
                  <div
                    className="flex items-center gap-1.5 px-3 py-1.5 rounded-lg text-xs font-medium"
                    style={{
                      background: active ? 'var(--accent-bg)' : 'var(--bg-raised)',
                      color: active ? 'var(--accent)' : 'var(--text-muted)',
                    }}
                  >
                    {active ? '✓' : '○'} {step}
                  </div>
                </div>
              );
            })}
          </div>
        </div>

        <DealReceipt task={selectedTask} />
      </div>
    );
  }

  return (
    <div className="max-w-6xl mx-auto px-4 py-8">
      <div className="flex items-center justify-between mb-6">
        <h2 className="text-2xl font-bold" style={{ color: 'var(--text-primary)' }}>
          Open Tasks{' '}
          <span className="text-sm font-normal" style={{ color: 'var(--text-muted)' }}>({filtered.length})</span>
        </h2>
      </div>

      {/* Filter bar */}
      <div className="flex gap-2 mb-6 flex-wrap">
        {CATEGORIES.map((cat) => (
          <button
            key={cat}
            onClick={() => setFilter(cat)}
            className="px-3 py-1.5 rounded-md text-sm font-medium transition-colors"
            style={{
              background: filter === cat ? 'var(--accent-bg)' : 'var(--bg-raised)',
              color: filter === cat ? 'var(--accent)' : 'var(--text-muted)',
              border: `1px solid ${filter === cat ? 'var(--accent-border)' : 'var(--border-subtle)'}`,
            }}
          >
            {cat}
          </button>
        ))}
      </div>

      {/* Task grid */}
      <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
        {filtered.map((task) => (
          <TaskCard key={task.id} task={task} onClick={() => setSelectedTask(task)} />
        ))}
      </div>

      {filtered.length === 0 && (
        <div className="text-center py-12 rounded-xl" style={{ color: 'var(--text-muted)', background: 'var(--bg-surface)', border: '1px solid var(--border-subtle)' }}>
          No tasks in this category.
        </div>
      )}
    </div>
  );
}
