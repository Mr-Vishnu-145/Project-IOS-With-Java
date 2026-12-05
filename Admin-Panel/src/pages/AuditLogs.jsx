import { useCallback, useEffect, useState } from 'react';
import { AlertCircle, ClipboardList, Lock, Search } from 'lucide-react';
import EmptyState from '../components/EmptyState';
import Pagination from '../components/Pagination';
import StatusBadge from '../components/StatusBadge';
import { extractErrorMessage } from '../services/api';
import { getAuditLogs } from '../services/adminService';
import { formatDateTime } from '../utils/formatters';

const AUDIT_ACTIONS = [
  'ADMIN_LOGIN',
  'ADMIN_LOGOUT',
  'SUSPEND_USER',
  'REACTIVATE_USER',
  'DELETE_USER',
  'CREATE_PROMPT',
  'UPDATE_PROMPT',
  'UPDATE_PROMPT_STATUS',
  'DELETE_PROMPT',
  'CREATE_CALM_ACTIVITY',
  'UPDATE_CALM_ACTIVITY',
  'UPDATE_CALM_STATUS',
  'DELETE_CALM_ACTIVITY',
  'UPDATE_SETTINGS',
  'RESET_SETTINGS',
];

export default function AuditLogs() {
  const [query, setQuery] = useState('');
  const [actionFilter, setActionFilter] = useState('');
  const [startDate, setStartDate] = useState('');
  const [endDate, setEndDate] = useState('');
  const [page, setPage] = useState(0);

  const [pageData, setPageData] = useState(null);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState('');

  const loadLogs = useCallback(async () => {
    setLoading(true);
    setError('');
    try {
      const response = await getAuditLogs({
        query: query.trim() || undefined,
        action: actionFilter || undefined,
        startDate: startDate || undefined,
        endDate: endDate || undefined,
        page,
        size: 15,
      });
      setPageData(response);
    } catch (err) {
      setError(extractErrorMessage(err, 'Failed to load audit logs.'));
    } finally {
      setLoading(false);
    }
  }, [query, actionFilter, startDate, endDate, page]);

  useEffect(() => {
    loadLogs();
  }, [loadLogs]);

  const logs = pageData?.content || [];

  return (
    <div className="space-y-6">
      <div className="flex flex-col justify-between gap-4 sm:flex-row sm:items-center">
        <div>
          <h1 className="text-2xl font-bold tracking-tight text-slate-900 dark:text-white">
            Immutable Audit Logs
          </h1>
          <p className="mt-1 text-sm text-slate-500 dark:text-slate-400">
            Security and moderation history. Records are append-only and cannot be edited or deleted.
          </p>
        </div>
        <div className="inline-flex items-center gap-2 rounded-xl border border-slate-200 bg-white px-3.5 py-2 text-xs font-medium text-slate-600 dark:border-slate-800 dark:bg-slate-900 dark:text-slate-300">
          <Lock className="h-4 w-4 text-brand-600" />
          Append-only · No secrets or journal notes recorded
        </div>
      </div>

      {/* Filters */}
      <div className="card-surface grid gap-3 p-4 sm:grid-cols-4">
        <div className="relative">
          <Search className="pointer-events-none absolute left-3.5 top-1/2 h-4 w-4 -translate-y-1/2 text-slate-400" />
          <input
            type="search"
            value={query}
            onChange={(e) => {
              setQuery(e.target.value);
              setPage(0);
            }}
            placeholder="Search actor, resource, summary..."
            className="input-control pl-10"
          />
        </div>
        <select
          value={actionFilter}
          onChange={(e) => {
            setActionFilter(e.target.value);
            setPage(0);
          }}
          className="input-control"
          aria-label="Filter by action"
        >
          <option value="">All Actions</option>
          {AUDIT_ACTIONS.map((act) => (
            <option key={act} value={act}>
              {act}
            </option>
          ))}
        </select>
        <input
          type="date"
          value={startDate}
          onChange={(e) => {
            setStartDate(e.target.value);
            setPage(0);
          }}
          className="input-control"
          aria-label="Audit start date"
        />
        <input
          type="date"
          value={endDate}
          onChange={(e) => {
            setEndDate(e.target.value);
            setPage(0);
          }}
          className="input-control"
          aria-label="Audit end date"
        />
      </div>

      {error && (
        <div className="flex items-center gap-2 rounded-xl border border-rose-200 bg-rose-50 px-4 py-3 text-sm text-rose-700 dark:border-rose-800 dark:bg-rose-950/40 dark:text-rose-300">
          <AlertCircle className="h-4 w-4 shrink-0" />
          <span>{error}</span>
        </div>
      )}

      <div className="card-surface overflow-hidden">
        {loading && logs.length === 0 ? (
          <div className="p-8 text-center text-sm text-slate-500">Loading audit events...</div>
        ) : logs.length === 0 ? (
          <div className="p-6">
            <EmptyState
              icon={ClipboardList}
              title="No audit events match your filters"
              description="Administrative actions such as user suspensions, prompt changes, and settings updates appear here."
            />
          </div>
        ) : (
          <div className="overflow-x-auto">
            <table className="w-full text-left text-sm">
              <thead className="border-b border-slate-200 bg-slate-50 text-xs uppercase text-slate-500 dark:border-slate-800 dark:bg-slate-800/60 dark:text-slate-400">
                <tr>
                  <th className="px-4 py-3 font-semibold">Timestamp</th>
                  <th className="px-4 py-3 font-semibold">Administrator</th>
                  <th className="px-4 py-3 font-semibold">Action</th>
                  <th className="px-4 py-3 font-semibold">Resource</th>
                  <th className="px-4 py-3 font-semibold">Outcome</th>
                  <th className="px-4 py-3 font-semibold">Details</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-slate-200/80 dark:divide-slate-800">
                {logs.map((entry) => (
                  <tr key={entry.id} className="hover:bg-slate-50/70 dark:hover:bg-slate-800/40">
                    <td className="whitespace-nowrap px-4 py-3 text-xs text-slate-500 dark:text-slate-400">
                      {formatDateTime(entry.createdAt)}
                    </td>
                    <td className="px-4 py-3 font-medium text-slate-900 dark:text-white">
                      {entry.actorEmail}
                    </td>
                    <td className="px-4 py-3">
                      <code className="rounded bg-slate-100 px-2 py-0.5 text-xs font-semibold text-slate-800 dark:bg-slate-800 dark:text-slate-200">
                        {entry.action}
                      </code>
                    </td>
                    <td className="px-4 py-3 text-xs text-slate-600 dark:text-slate-300">
                      <span className="font-semibold">{entry.resourceType}</span>
                      {entry.resourceId && (
                        <span className="block font-mono text-[11px] text-slate-400">{entry.resourceId}</span>
                      )}
                    </td>
                    <td className="px-4 py-3">
                      <StatusBadge value={entry.outcome} />
                    </td>
                    <td className="px-4 py-3 text-xs text-slate-600 dark:text-slate-300">
                      {entry.summary || '—'}
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}

        <Pagination
          page={pageData?.page || 0}
          totalPages={pageData?.totalPages || 0}
          totalElements={pageData?.totalElements}
          onPageChange={setPage}
        />
      </div>
    </div>
  );
}
