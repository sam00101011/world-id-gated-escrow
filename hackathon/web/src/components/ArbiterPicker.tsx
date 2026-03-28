import { useState } from 'react';

interface ArbiterPickerProps {
  value: string;
  onChange: (addr: string) => void;
  onBlur?: () => void;
  error?: string;
}

interface SuggestedArbiter {
  address: string;
  handle: string;
  judgments: number;
  medianResponseHours: number;
  tags: string[];
  reliability: 'Highly reliable' | 'Reliable' | 'New';
  active: boolean;
}

const MOCK_ARBITERS: SuggestedArbiter[] = [
  {
    address: '0x1234567890abcdef1234567890abcdef12345678',
    handle: 'arbiter-alpha',
    judgments: 47,
    medianResponseHours: 4,
    tags: ['Code Review', 'Research'],
    reliability: 'Highly reliable',
    active: true,
  },
  {
    address: '0xabcdef1234567890abcdef1234567890abcdef12',
    handle: 'veritas-judge',
    judgments: 23,
    medianResponseHours: 12,
    tags: ['Content', 'Data Labeling'],
    reliability: 'Reliable',
    active: true,
  },
  {
    address: '0x9876543210fedcba9876543210fedcba98765432',
    handle: 'fair-scorer',
    judgments: 8,
    medianResponseHours: 2,
    tags: ['Code Review'],
    reliability: 'Reliable',
    active: true,
  },
  {
    address: '0xfedcba9876543210fedcba9876543210fedcba98',
    handle: 'deep-review',
    judgments: 61,
    medianResponseHours: 18,
    tags: ['Research', 'Content'],
    reliability: 'Highly reliable',
    active: false,
  },
];

export default function ArbiterPicker({ value, onChange, onBlur, error }: ArbiterPickerProps) {
  const [mode, setMode] = useState<'suggested' | 'manual'>('suggested');
  const activeArbiters = MOCK_ARBITERS.filter((a) => a.active);

  if (mode === 'manual') {
    return (
      <div>
        <label className="block text-sm mb-1" style={{ color: 'var(--text-secondary)' }}>
          Arbiter Address
        </label>
        <p className="text-xs mb-1" style={{ color: 'var(--text-muted)' }}>
          The arbiter must be a World ID-verified human
        </p>
        <input
          type="text"
          value={value}
          onChange={(e) => onChange(e.target.value)}
          onBlur={onBlur}
          placeholder="0x..."
          className="w-full rounded-lg px-3 py-2 text-sm font-mono transition-colors"
          style={{
            background: 'var(--bg-raised)',
            border: '1px solid var(--border-subtle)',
            color: 'var(--text-primary)',
          }}
          required
        />
        {error && (
          <p className="text-xs mt-1" style={{ color: 'var(--fail)' }}>
            {error}
          </p>
        )}
        <button
          type="button"
          onClick={() => setMode('suggested')}
          className="text-xs mt-2 hover:underline"
          style={{ color: 'var(--accent)' }}
        >
          ← Back to suggestions
        </button>
      </div>
    );
  }

  return (
    <div>
      <label className="block text-sm mb-0.5" style={{ color: 'var(--text-secondary)' }}>
        Suggested Arbiters
      </label>
      <p className="text-xs mb-3" style={{ color: 'var(--text-muted)' }}>
        World ID-verified humans recommended for reliability and responsiveness
      </p>

      <div className="space-y-2">
        {activeArbiters.map((arbiter) => {
          const selected = value === arbiter.address;
          return (
            <div
              key={arbiter.address}
              className="rounded-lg p-3 cursor-pointer transition-all"
              style={{
                background: selected ? 'var(--accent-bg)' : 'var(--bg-raised)',
                border: `1px solid ${selected ? 'var(--accent-border)' : 'var(--border-subtle)'}`,
              }}
              onClick={() => onChange(arbiter.address)}
            >
              <div className="flex items-center justify-between mb-1.5">
                <div className="text-sm font-semibold" style={{ color: 'var(--text-primary)' }}>
                  {arbiter.handle}
                </div>
                <span
                  className="text-xs px-1.5 py-0.5 rounded"
                  style={{
                    background: 'var(--pass-bg)',
                    color: 'var(--pass)',
                    border: '1px solid var(--pass-border)',
                  }}
                >
                  Verified
                </span>
              </div>
              <div className="flex flex-wrap gap-2 text-xs" style={{ color: 'var(--text-muted)' }}>
                <span>~{arbiter.medianResponseHours}h response</span>
                <span>·</span>
                <span>{arbiter.judgments} judgments</span>
              </div>
              <div className="flex flex-wrap gap-1.5 mt-2">
                {arbiter.tags.map((tag) => (
                  <span
                    key={tag}
                    className="text-xs px-1.5 py-0.5 rounded"
                    style={{ background: 'var(--bg-surface)', color: 'var(--text-muted)' }}
                  >
                    {tag}
                  </span>
                ))}
                <span
                  className="text-xs px-1.5 py-0.5 rounded"
                  style={{
                    background:
                      arbiter.reliability === 'Highly reliable'
                        ? 'var(--accent-bg)'
                        : 'var(--bg-surface)',
                    color:
                      arbiter.reliability === 'Highly reliable'
                        ? 'var(--accent)'
                        : 'var(--text-muted)',
                  }}
                >
                  {arbiter.reliability}
                </span>
              </div>
              {selected && (
                <div className="text-xs mt-2 font-mono" style={{ color: 'var(--accent)' }}>
                  ✓ Selected — {arbiter.address.slice(0, 6)}...{arbiter.address.slice(-4)}
                </div>
              )}
            </div>
          );
        })}
      </div>

      {error && (
        <p className="text-xs mt-2" style={{ color: 'var(--fail)' }}>
          {error}
        </p>
      )}

      <button
        type="button"
        onClick={() => setMode('manual')}
        className="text-xs mt-3 hover:underline"
        style={{ color: 'var(--accent)' }}
      >
        Use a specific address instead
      </button>
    </div>
  );
}
