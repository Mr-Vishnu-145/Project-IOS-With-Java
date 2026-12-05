import { useCallback, useEffect, useState } from 'react';
import {
  AlertCircle,
  Archive,
  BookOpen,
  CheckCircle2,
  Edit3,
  Globe,
  Plus,
  Search,
  Trash2,
  X,
} from 'lucide-react';
import ConfirmDialog from '../components/ConfirmDialog';
import EmptyState from '../components/EmptyState';
import Pagination from '../components/Pagination';
import StatusBadge from '../components/StatusBadge';
import { extractErrorMessage } from '../services/api';
import {
  createPrompt,
  deletePrompt,
  getPrompts,
  updatePrompt,
  updatePromptStatus,
} from '../services/adminService';

const PROMPT_CATEGORIES = [
  'Gratitude',
  'Self-Growth',
  'Mindfulness',
  'Daily Reflection',
  'Relationships',
  'Daily Wins',
  'Emotional Awareness',
];

const EMPTY_FORM = {
  category: 'Gratitude',
  question: '',
  helperText: '',
  status: 'Draft',
  displayOrder: 0,
};

export default function ReflectionPrompts() {
  const [query, setQuery] = useState('');
  const [categoryFilter, setCategoryFilter] = useState('');
  const [statusFilter, setStatusFilter] = useState('');
  const [page, setPage] = useState(0);

  const [pageData, setPageData] = useState(null);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState('');
  const [notice, setNotice] = useState('');

  const [modalOpen, setModalOpen] = useState(false);
  const [editingItem, setEditingItem] = useState(null);
  const [form, setForm] = useState(EMPTY_FORM);
  const [saving, setSaving] = useState(false);

  const [deleteTarget, setDeleteTarget] = useState(null);
  const [deleting, setDeleting] = useState(false);

  const loadPrompts = useCallback(async () => {
    setLoading(true);
    setError('');
    try {
      const response = await getPrompts({
        query: query.trim() || undefined,
        category: categoryFilter || undefined,
        status: statusFilter || undefined,
        page,
        size: 10,
      });
      setPageData(response);
    } catch (err) {
      setError(extractErrorMessage(err, 'Failed to load reflection prompts.'));
    } finally {
      setLoading(false);
    }
  }, [query, categoryFilter, statusFilter, page]);

  useEffect(() => {
    loadPrompts();
  }, [loadPrompts]);

  const openCreateModal = () => {
    setEditingItem(null);
    setForm(EMPTY_FORM);
    setError('');
    setNotice('');
    setModalOpen(true);
  };

  const openEditModal = (item) => {
    setEditingItem(item);
    setForm({
      category: item.category,
      question: item.question,
      helperText: item.helperText || '',
      status: item.status,
      displayOrder: item.displayOrder ?? 0,
    });
    setError('');
    setNotice('');
    setModalOpen(true);
  };

  const handleSave = async (e) => {
    e.preventDefault();
    if (!form.question.trim()) {
      setError('Prompt question is required.');
      return;
    }
    setSaving(true);
    setError('');
    try {
      const payload = {
        category: form.category.trim(),
        question: form.question.trim(),
        helperText: form.helperText.trim() || null,
        status: form.status,
        displayOrder: Number(form.displayOrder) || 0,
      };
      if (editingItem) {
        await updatePrompt(editingItem.id, payload);
        setNotice('Reflection prompt updated.');
      } else {
        await createPrompt(payload);
        setNotice('Reflection prompt created.');
      }
      setModalOpen(false);
      await loadPrompts();
    } catch (err) {
      setError(extractErrorMessage(err, 'Failed to save prompt.'));
    } finally {
      setSaving(false);
    }
  };

  const handleStatusChange = async (item, nextStatus) => {
    setError('');
    try {
      await updatePromptStatus(item.id, nextStatus);
      setNotice(`Prompt marked as ${nextStatus}. Changes are live on /api/content/prompts.`);
      await loadPrompts();
    } catch (err) {
      setError(extractErrorMessage(err, 'Failed to update prompt status.'));
    }
  };

  const handleDeleteConfirm = async () => {
    if (!deleteTarget) return;
    setDeleting(true);
    setError('');
    try {
      await deletePrompt(deleteTarget.id);
      setDeleteTarget(null);
      setNotice('Prompt deleted.');
      await loadPrompts();
    } catch (err) {
      setError(extractErrorMessage(err, 'Failed to delete prompt.'));
      setDeleteTarget(null);
    } finally {
      setDeleting(false);
    }
  };

  const prompts = pageData?.content || [];

  return (
    <div className="space-y-6">
      <div className="flex flex-col justify-between gap-4 sm:flex-row sm:items-center">
        <div>
          <h1 className="text-2xl font-bold tracking-tight text-slate-900 dark:text-white">
            Reflection Prompts
          </h1>
          <p className="mt-1 text-sm text-slate-500 dark:text-slate-400">
            Published prompts sync directly to the iOS app via <code className="text-xs">/api/content/prompts</code>.
          </p>
        </div>
        <button type="button" onClick={openCreateModal} className="btn-primary">
          <Plus className="h-4 w-4" />
          New Prompt
        </button>
      </div>

      {/* Filters */}
      <div className="card-surface grid gap-3 p-4 sm:grid-cols-4">
        <div className="relative sm:col-span-2">
          <Search className="pointer-events-none absolute left-3.5 top-1/2 h-4 w-4 -translate-y-1/2 text-slate-400" />
          <input
            type="search"
            value={query}
            onChange={(e) => {
              setQuery(e.target.value);
              setPage(0);
            }}
            placeholder="Search prompt question or category..."
            className="input-control pl-10"
          />
        </div>
        <select
          value={categoryFilter}
          onChange={(e) => {
            setCategoryFilter(e.target.value);
            setPage(0);
          }}
          className="input-control"
          aria-label="Filter by category"
        >
          <option value="">All Categories</option>
          {PROMPT_CATEGORIES.map((cat) => (
            <option key={cat} value={cat}>
              {cat}
            </option>
          ))}
        </select>
        <select
          value={statusFilter}
          onChange={(e) => {
            setStatusFilter(e.target.value);
            setPage(0);
          }}
          className="input-control"
          aria-label="Filter by status"
        >
          <option value="">All Statuses</option>
          <option value="Draft">Draft</option>
          <option value="Published">Published</option>
          <option value="Archived">Archived</option>
        </select>
      </div>

      {notice && (
        <div className="flex items-center gap-2 rounded-xl border border-emerald-200 bg-emerald-50 px-4 py-3 text-sm text-emerald-700 dark:border-emerald-800 dark:bg-emerald-950/40 dark:text-emerald-300">
          <CheckCircle2 className="h-4 w-4 shrink-0" />
          <span>{notice}</span>
        </div>
      )}

      {error && (
        <div className="flex items-center gap-2 rounded-xl border border-rose-200 bg-rose-50 px-4 py-3 text-sm text-rose-700 dark:border-rose-800 dark:bg-rose-950/40 dark:text-rose-300">
          <AlertCircle className="h-4 w-4 shrink-0" />
          <span>{error}</span>
        </div>
      )}

      <div className="card-surface overflow-hidden">
        {loading && prompts.length === 0 ? (
          <div className="p-8 text-center text-sm text-slate-500">Loading prompts...</div>
        ) : prompts.length === 0 ? (
          <div className="p-6">
            <EmptyState
              icon={BookOpen}
              title="No reflection prompts yet"
              description="Create prompts to inspire daily user journaling without an app release."
              action={
                <button type="button" onClick={openCreateModal} className="btn-primary">
                  <Plus className="h-4 w-4" />
                  Create First Prompt
                </button>
              }
            />
          </div>
        ) : (
          <div className="divide-y divide-slate-200/80 dark:divide-slate-800">
            {prompts.map((item) => (
              <div key={item.id} className="flex flex-col justify-between gap-4 p-4 sm:flex-row sm:items-center">
                <div className="space-y-1">
                  <div className="flex flex-wrap items-center gap-2">
                    <span className="rounded-lg bg-brand-50 px-2.5 py-0.5 text-xs font-semibold text-brand-700 dark:bg-brand-950/60 dark:text-brand-300">
                      {item.category}
                    </span>
                    <StatusBadge value={item.status} />
                    <span className="text-xs text-slate-400">Order #{item.displayOrder}</span>
                  </div>
                  <p className="text-sm font-semibold text-slate-900 dark:text-white">{item.question}</p>
                  {item.helperText && (
                    <p className="text-xs text-slate-500 dark:text-slate-400">{item.helperText}</p>
                  )}
                </div>

                <div className="flex shrink-0 flex-wrap items-center gap-2">
                  {item.status !== 'Published' && (
                    <button
                      type="button"
                      onClick={() => handleStatusChange(item, 'Published')}
                      className="btn-secondary px-2.5 py-1 text-xs text-emerald-700 dark:text-emerald-300"
                    >
                      <Globe className="h-3.5 w-3.5" />
                      Publish
                    </button>
                  )}
                  {item.status === 'Published' && (
                    <button
                      type="button"
                      onClick={() => handleStatusChange(item, 'Draft')}
                      className="btn-secondary px-2.5 py-1 text-xs"
                    >
                      Unpublish
                    </button>
                  )}
                  {item.status !== 'Archived' && (
                    <button
                      type="button"
                      onClick={() => handleStatusChange(item, 'Archived')}
                      className="btn-secondary px-2.5 py-1 text-xs"
                      title="Archive prompt"
                    >
                      <Archive className="h-3.5 w-3.5" />
                      Archive
                    </button>
                  )}
                  <button
                    type="button"
                    onClick={() => openEditModal(item)}
                    className="rounded-xl p-1.5 text-slate-500 hover:bg-slate-100 hover:text-slate-900 dark:text-slate-400 dark:hover:bg-slate-800"
                    aria-label="Edit prompt"
                  >
                    <Edit3 className="h-4 w-4" />
                  </button>
                  <button
                    type="button"
                    onClick={() => setDeleteTarget(item)}
                    className="rounded-xl p-1.5 text-rose-600 hover:bg-rose-50 dark:text-rose-400 dark:hover:bg-rose-950/40"
                    aria-label="Delete prompt"
                  >
                    <Trash2 className="h-4 w-4" />
                  </button>
                </div>
              </div>
            ))}
          </div>
        )}

        <Pagination
          page={pageData?.page || 0}
          totalPages={pageData?.totalPages || 0}
          totalElements={pageData?.totalElements}
          onPageChange={setPage}
        />
      </div>

      {/* Create / Edit Modal */}
      {modalOpen && (
        <div
          className="fixed inset-0 z-50 flex items-center justify-center bg-slate-950/60 p-4 backdrop-blur-sm"
          role="dialog"
          aria-modal="true"
        >
          <div className="w-full max-w-lg rounded-2xl border border-slate-200 bg-white p-6 shadow-xl dark:border-slate-800 dark:bg-slate-900">
            <div className="mb-4 flex items-center justify-between">
              <h2 className="text-lg font-bold text-slate-900 dark:text-white">
                {editingItem ? 'Edit Reflection Prompt' : 'Create Reflection Prompt'}
              </h2>
              <button
                type="button"
                onClick={() => setModalOpen(false)}
                className="rounded-lg p-1 text-slate-400 hover:bg-slate-100 dark:hover:bg-slate-800"
              >
                <X className="h-5 w-5" />
              </button>
            </div>

            <form onSubmit={handleSave} className="space-y-4">
              <div className="grid gap-4 sm:grid-cols-2">
                <div>
                  <label className="mb-1 block text-xs font-semibold text-slate-700 dark:text-slate-300">
                    Category
                  </label>
                  <select
                    value={form.category}
                    onChange={(e) => setForm({ ...form, category: e.target.value })}
                    className="input-control"
                  >
                    {PROMPT_CATEGORIES.map((cat) => (
                      <option key={cat} value={cat}>
                        {cat}
                      </option>
                    ))}
                  </select>
                </div>

                <div>
                  <label className="mb-1 block text-xs font-semibold text-slate-700 dark:text-slate-300">
                    Status
                  </label>
                  <select
                    value={form.status}
                    onChange={(e) => setForm({ ...form, status: e.target.value })}
                    className="input-control"
                  >
                    <option value="Draft">Draft</option>
                    <option value="Published">Published</option>
                    <option value="Archived">Archived</option>
                  </select>
                </div>
              </div>

              <div>
                <label className="mb-1 block text-xs font-semibold text-slate-700 dark:text-slate-300">
                  Prompt Question
                </label>
                <textarea
                  rows={3}
                  maxLength={500}
                  required
                  value={form.question}
                  onChange={(e) => setForm({ ...form, question: e.target.value })}
                  placeholder="What small moment brought you a sense of calm today?"
                  className="input-control"
                />
              </div>

              <div>
                <label className="mb-1 block text-xs font-semibold text-slate-700 dark:text-slate-300">
                  Gentle Guidance / Helper Text (Optional)
                </label>
                <input
                  type="text"
                  maxLength={500}
                  value={form.helperText}
                  onChange={(e) => setForm({ ...form, helperText: e.target.value })}
                  placeholder="Take two quiet breaths before writing..."
                  className="input-control"
                />
              </div>

              <div>
                <label className="mb-1 block text-xs font-semibold text-slate-700 dark:text-slate-300">
                  Display Order
                </label>
                <input
                  type="number"
                  min={0}
                  value={form.displayOrder}
                  onChange={(e) => setForm({ ...form, displayOrder: e.target.value })}
                  className="input-control w-32"
                />
              </div>

              <div className="flex justify-end gap-2.5 pt-2">
                <button type="button" onClick={() => setModalOpen(false)} className="btn-secondary">
                  Cancel
                </button>
                <button type="submit" disabled={saving} className="btn-primary">
                  {saving ? 'Saving...' : editingItem ? 'Save Changes' : 'Create Prompt'}
                </button>
              </div>
            </form>
          </div>
        </div>
      )}

      <ConfirmDialog
        open={Boolean(deleteTarget)}
        danger
        loading={deleting}
        title="Delete Reflection Prompt"
        message="Are you sure you want to permanently remove this reflection prompt?"
        confirmLabel="Delete Prompt"
        onConfirm={handleDeleteConfirm}
        onCancel={() => setDeleteTarget(null)}
      />
    </div>
  );
}
