import { useCallback, useEffect, useState } from 'react';
import {
  Area,
  AreaChart,
  Bar,
  BarChart,
  CartesianGrid,
  Cell,
  Pie,
  PieChart,
  ResponsiveContainer,
  Tooltip,
  XAxis,
  YAxis,
} from 'recharts';
import {
  AlertCircle,
  BarChart3,
  Calendar,
  Lock,
  MessageSquareHeart,
  RefreshCw,
  Users,
} from 'lucide-react';
import EmptyState from '../components/EmptyState';
import StatCard from '../components/StatCard';
import { extractErrorMessage } from '../services/api';
import { getAnalyticsReport } from '../services/adminService';
import { defaultDateRange, formatShortDate } from '../utils/formatters';

const CHART_COLORS = ['#357e69', '#4e9b84', '#6366f1', '#f59e0b', '#ec4899', '#0ea5e9', '#8b5cf6'];

export default function Analytics() {
  const initialRange = defaultDateRange(30);
  const [startDate, setStartDate] = useState(initialRange.startDate);
  const [endDate, setEndDate] = useState(initialRange.endDate);
  const [report, setReport] = useState(null);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState('');

  const loadAnalytics = useCallback(async () => {
    setLoading(true);
    setError('');
    try {
      const response = await getAnalyticsReport({ startDate, endDate });
      setReport(response);
    } catch (err) {
      setError(extractErrorMessage(err, 'Failed to load analytics report.'));
    } finally {
      setLoading(false);
    }
  }, [startDate, endDate]);

  useEffect(() => {
    loadAnalytics();
  }, [loadAnalytics]);

  const applyPreset = (days) => {
    const next = defaultDateRange(days);
    setStartDate(next.startDate);
    setEndDate(next.endDate);
  };

  return (
    <div className="space-y-6">
      <div className="flex flex-col justify-between gap-4 sm:flex-row sm:items-end">
        <div>
          <h1 className="text-2xl font-bold tracking-tight text-slate-900 dark:text-white">
            Privacy-Preserving Analytics
          </h1>
          <p className="mt-1 text-sm text-slate-500 dark:text-slate-400">
            Aggregated usage metrics only. Individual mood histories and private entries are never queried.
          </p>
        </div>

        <div className="flex flex-wrap items-center gap-2">
          {[7, 30, 90].map((days) => (
            <button
              key={days}
              type="button"
              onClick={() => applyPreset(days)}
              className="btn-secondary px-3 py-1.5 text-xs"
            >
              {days}d
            </button>
          ))}
          <div className="flex items-center gap-2 rounded-xl border border-slate-200 bg-white px-3 py-1.5 text-sm dark:border-slate-800 dark:bg-slate-900">
            <Calendar className="h-4 w-4 text-slate-400" />
            <input
              type="date"
              value={startDate}
              onChange={(e) => setStartDate(e.target.value)}
              className="bg-transparent text-xs font-medium text-slate-700 focus:outline-none dark:text-slate-200"
              aria-label="Analytics start date"
            />
            <span className="text-slate-400">to</span>
            <input
              type="date"
              value={endDate}
              onChange={(e) => setEndDate(e.target.value)}
              className="bg-transparent text-xs font-medium text-slate-700 focus:outline-none dark:text-slate-200"
              aria-label="Analytics end date"
            />
          </div>
          <button type="button" onClick={loadAnalytics} className="btn-secondary" disabled={loading}>
            <RefreshCw className={`h-4 w-4 ${loading ? 'animate-spin' : ''}`} />
          </button>
        </div>
      </div>

      {error && (
        <div className="flex items-center gap-2 rounded-xl border border-rose-200 bg-rose-50 px-4 py-3 text-sm text-rose-700 dark:border-rose-800 dark:bg-rose-950/40 dark:text-rose-300">
          <AlertCircle className="h-4 w-4 shrink-0" />
          <span>{error}</span>
        </div>
      )}

      {loading && !report ? (
        <div className="grid gap-4 sm:grid-cols-3">
          {[...Array(3)].map((_, i) => (
            <div key={i} className="card-surface h-28 animate-pulse bg-slate-100 dark:bg-slate-900" />
          ))}
        </div>
      ) : report ? (
        <>
          <div className="grid gap-4 sm:grid-cols-3">
            <StatCard
              title="Entries in Window"
              value={report.totalEntriesInRange}
              subtitle={`${formatShortDate(report.startDate)} – ${formatShortDate(report.endDate)}`}
              icon={BarChart3}
              accent="brand"
            />
            <StatCard
              title="Active Contributors"
              value={report.activeContributorsInRange}
              subtitle={`Minimum threshold: ${report.privacyThreshold} contributors`}
              icon={Users}
              accent="indigo"
            />
            <StatCard
              title="Guided Reflection Responses"
              value={report.totalPromptResponses}
              subtitle="Completed prompt reflections"
              icon={MessageSquareHeart}
              accent="emerald"
            />
          </div>

          <div className="grid gap-6 lg:grid-cols-2">
            <div className="card-surface p-5">
              <h2 className="mb-1 text-base font-semibold text-slate-900 dark:text-white">
                Daily Journaling Volume
              </h2>
              <p className="mb-4 text-xs text-slate-500 dark:text-slate-400">
                Aggregate count of journal entries created per date
              </p>
              <div className="h-64 w-full">
                <ResponsiveContainer width="100%" height="100%">
                  <AreaChart data={report.entriesByDay || []}>
                    <CartesianGrid strokeDasharray="3 3" stroke="#e2e8f0" vertical={false} />
                    <XAxis dataKey="date" tickFormatter={formatShortDate} tick={{ fontSize: 11 }} />
                    <YAxis allowDecimals={false} tick={{ fontSize: 11 }} />
                    <Tooltip labelFormatter={formatShortDate} />
                    <Area
                      type="monotone"
                      dataKey="count"
                      name="Entries"
                      stroke="#357e69"
                      fill="#abd5c6"
                      fillOpacity={0.5}
                      strokeWidth={2}
                    />
                  </AreaChart>
                </ResponsiveContainer>
              </div>
            </div>

            <div className="card-surface p-5">
              <h2 className="mb-1 text-base font-semibold text-slate-900 dark:text-white">
                Daily Account Growth
              </h2>
              <p className="mb-4 text-xs text-slate-500 dark:text-slate-400">
                New accounts created per day
              </p>
              <div className="h-64 w-full">
                <ResponsiveContainer width="100%" height="100%">
                  <BarChart data={report.registrationsByDay || []}>
                    <CartesianGrid strokeDasharray="3 3" stroke="#e2e8f0" vertical={false} />
                    <XAxis dataKey="date" tickFormatter={formatShortDate} tick={{ fontSize: 11 }} />
                    <YAxis allowDecimals={false} tick={{ fontSize: 11 }} />
                    <Tooltip labelFormatter={formatShortDate} />
                    <Bar dataKey="count" name="New Users" fill="#6366f1" radius={[6, 6, 0, 0]} />
                  </BarChart>
                </ResponsiveContainer>
              </div>
            </div>
          </div>

          {report.privacySuppressedSmallGroups ? (
            <div className="card-surface flex items-start gap-3 border-amber-200 bg-amber-50 p-5 text-sm text-amber-800 dark:border-amber-800 dark:bg-amber-950/40 dark:text-amber-300">
              <Lock className="mt-0.5 h-5 w-5 shrink-0" />
              <div>
                <p className="font-semibold">Cohort Breakdowns Suppressed for Anonymity</p>
                <p className="mt-1 text-xs">
                  Mood, category, and entry status breakdowns are suppressed when fewer than{' '}
                  {report.privacyThreshold} unique contributors or entries appear in the selected date window so no
                  individual user patterns can be inferred.
                </p>
              </div>
            </div>
          ) : (
            <div className="grid gap-6 lg:grid-cols-2">
              <div className="card-surface p-5">
                <h2 className="mb-1 text-base font-semibold text-slate-900 dark:text-white">
                  Mood Distribution
                </h2>
                <p className="mb-4 text-xs text-slate-500 dark:text-slate-400">
                  Aggregate mood share across contributors
                </p>
                {report.moodDistribution?.length > 0 ? (
                  <div className="h-64 w-full">
                    <ResponsiveContainer width="100%" height="100%">
                      <PieChart>
                        <Pie
                          data={report.moodDistribution}
                          dataKey="count"
                          nameKey="name"
                          cx="50%"
                          cy="50%"
                          innerRadius={52}
                          outerRadius={88}
                          paddingAngle={3}
                          label={({ name, percentage }) => `${name} (${percentage}%)`}
                        >
                          {report.moodDistribution.map((entry, idx) => (
                            <Cell key={entry.name} fill={CHART_COLORS[idx % CHART_COLORS.length]} />
                          ))}
                        </Pie>
                        <Tooltip formatter={(val, _, item) => [`${val} entries (${item.payload.percentage}%)`, item.payload.name]} />
                      </PieChart>
                    </ResponsiveContainer>
                  </div>
                ) : (
                  <EmptyState icon={BarChart3} title="No mood data in range" />
                )}
              </div>

              <div className="card-surface p-5">
                <h2 className="mb-1 text-base font-semibold text-slate-900 dark:text-white">
                  Journal Category Breakdown
                </h2>
                <p className="mb-4 text-xs text-slate-500 dark:text-slate-400">
                  Entries by high-level reflection category
                </p>
                {report.categoryDistribution?.length > 0 ? (
                  <div className="h-64 w-full">
                    <ResponsiveContainer width="100%" height="100%">
                      <BarChart data={report.categoryDistribution} layout="vertical" margin={{ left: 20 }}>
                        <CartesianGrid strokeDasharray="3 3" stroke="#e2e8f0" horizontal={false} />
                        <XAxis type="number" allowDecimals={false} tick={{ fontSize: 11 }} />
                        <YAxis dataKey="name" type="category" width={100} tick={{ fontSize: 12 }} />
                        <Tooltip formatter={(val, _, item) => [`${val} (${item.payload.percentage}%)`, 'Entries']} />
                        <Bar dataKey="count" fill="#4e9b84" radius={[0, 6, 6, 0]} />
                      </BarChart>
                    </ResponsiveContainer>
                  </div>
                ) : (
                  <EmptyState icon={BarChart3} title="No category data in range" />
                )}
              </div>
            </div>
          )}
        </>
      ) : null}
    </div>
  );
}
