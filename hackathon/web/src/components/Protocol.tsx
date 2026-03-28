import { useState, useEffect } from 'react';
import { getTasks, type Task } from '../lib/api';
import CreateDeal from './CreateDeal';
import ScoreDeal from './ScoreDeal';
import DealReceipt from './DealReceipt';

export default function Protocol() {
  const [tasks, setTasks] = useState<Task[]>([]);
  const [loading, setLoading] = useState(true);

  const fetchTasks = async () => {
    setLoading(true);
    const data = await getTasks();
    setTasks(data);
    setLoading(false);
  };

  useEffect(() => {
    fetchTasks();
  }, []);

  return (
    <div className="max-w-6xl mx-auto px-4 py-8">
      <h2 className="text-2xl font-bold mb-6" style={{ color: 'var(--text-primary)' }}>Protocol Interface</h2>

      <div className="grid grid-cols-1 lg:grid-cols-2 gap-8 mb-8">
        <CreateDeal onCreated={fetchTasks} />
        <ScoreDeal tasks={tasks} onScored={fetchTasks} />
      </div>

      {/* Active Deals — with divider */}
      <div className="pt-8" style={{ borderTop: '1px solid var(--border-subtle)' }}>
        <div className="flex items-center justify-between mb-4">
          <h3 className="text-lg font-semibold" style={{ color: 'var(--text-primary)' }}>
            Active Deals{' '}
            <span className="text-sm font-normal" style={{ color: 'var(--text-muted)' }}>({tasks.length})</span>
          </h3>
          <button
            onClick={fetchTasks}
            className="text-sm transition-colors"
            style={{ color: 'var(--accent)' }}
          >
            ↻ Refresh
          </button>
        </div>
        {loading ? (
          <div className="space-y-4">
            {[1, 2, 3].map((i) => (
              <div key={i} className="rounded-xl p-5 animate-pulse" style={{ background: 'var(--bg-surface)', border: '1px solid var(--border-subtle)' }}>
                <div className="h-4 rounded w-1/3 mb-3" style={{ background: 'var(--bg-raised)' }} />
                <div className="h-3 rounded w-2/3" style={{ background: 'var(--bg-raised)' }} />
              </div>
            ))}
          </div>
        ) : tasks.length === 0 ? (
          <div className="text-center py-8 rounded-xl" style={{ color: 'var(--text-muted)', background: 'var(--bg-surface)', border: '1px solid var(--border-subtle)' }}>
            No deals yet. Create one above!
          </div>
        ) : (
          <div className="space-y-4">
            {tasks.map((task) => (
              <DealReceipt key={task.id} task={task} />
            ))}
          </div>
        )}
      </div>
    </div>
  );
}
