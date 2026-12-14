import { useQuery } from '@tanstack/react-query'
import { Card } from '../../../components/ui/Card'
import { ErrorState, LoadingState } from '../../../components/ui/states'
import { EmptyState } from '../../../components/ui/EmptyState'
import { DatabaseBackup, ExternalLink } from 'lucide-react'
import { t } from '../../../i18n'
import { db } from '../../../lib/supabase'

/**
 * شاشة «النسخ الاحتياطية» في أدمن المنصة (طلب المالك 2026-12-13):
 * قائمة كل النسخ من جدول `backup_runs` مع لينك تحميل لكل نسخة.
 * القراءة محمية بسياسة `backup_runs_admin_read` (أدمن المنصة فقط).
 */
interface BackupRunRow {
  id: string
  source: string | null
  started_at: string | null
  finished_at: string | null
  status: string | null
  archive_sha256: string | null
  archive_bytes: number | null
  error: string | null
}

const COLS =
  'id, source, started_at, finished_at, status, archive_sha256, archive_bytes, error'

function formatBytes(n: number | null): string {
  if (!n || n <= 0) return '—'
  if (n < 1024) return `${n} B`
  if (n < 1024 * 1024) return `${(n / 1024).toFixed(1)} KB`
  return `${(n / (1024 * 1024)).toFixed(2)} MB`
}

function formatStamp(v: string | null): string {
  if (!v) return '—'
  const d = new Date(v)
  if (Number.isNaN(d.getTime())) return v
  return d.toLocaleString('ar-EG', { dateStyle: 'short', timeStyle: 'short' })
}

/**
 * لينك التحميل حسب المسار (قرار المالك 2026-12-14: درايف اتشال):
 * - المسار ب (GitHub Actions) بينزل Release في ريبو mister-backups → لينك الـReleases.
 * - المسار أ (Edge Function) بينزل في bucket خاص → مفيش لينك عام، والنص بيقول مكانه.
 */
function archiveLink(row: BackupRunRow): string | null {
  return row.source === 'github' ? 'https://github.com/mister-teachers-app/mister-backups/releases' : null
}

export function BackupsPage() {
  const q = useQuery({
    queryKey: ['platform-admin', 'backup-runs'],
    queryFn: async () => {
      // backup_runs مش في الأنواع المولّدة بعد — القراءة محمية بسياسة
      // backup_runs_admin_read على القاعدة، والصب هنا مقصود.
      const client = db() as unknown as {
        from: (tbl: string) => {
          select: (c: string) => {
            order: (col: string, o: { ascending: boolean }) => {
              limit: (n: number) => Promise<{ data: unknown[] | null; error: unknown }>
            }
          }
        }
      }
      const { data, error } = await client
        .from('backup_runs')
        .select(COLS)
        .order('started_at', { ascending: false })
        .limit(100)
      if (error) throw error
      return (data ?? []) as unknown as BackupRunRow[]
    },
  })

  if (q.isPending) return <LoadingState />
  if (q.isError) {
    return <ErrorState message={q.error instanceof Error ? q.error.message : t('platformAdmin.backupsError')} />
  }
  const rows = q.data ?? []

  return (
    <div>
      <Card className="rise-in">
        <h3 className="type-section mt-0 mb-1 flex items-center gap-2">
          <DatabaseBackup size={22} className="text-primary" />
          {t('platformAdmin.backupsTitle')}
        </h3>
        <p className="text-muted text-[13.5px] mb-0 leading-relaxed">{t('platformAdmin.backupsIntro')}</p>
      </Card>

      {rows.length === 0 ? (
        <Card className="rise-in">
          <EmptyState
            icon={DatabaseBackup}
            title={t('platformAdmin.backupsEmptyTitle')}
            hint={t('platformAdmin.backupsEmptyHint')}
          />
        </Card>
      ) : (
        <div className="mt-3 flex flex-col gap-2">
          {rows.map((r) => {
            const link = archiveLink(r)
            return (
              <Card key={r.id} className="rise-in">
                <div className="flex items-start justify-between gap-3 flex-wrap">
                  <div className="min-w-0">
                    <div className="font-bold text-[15px]">
                      {formatStamp(r.started_at)}
                      <span className="text-muted font-normal text-[13px]"> · {r.source ?? '—'}</span>
                    </div>
                    <div className="text-muted text-[13px] mt-0.5">
                      {t('platformAdmin.backupsSize')}: <span dir="ltr">{formatBytes(r.archive_bytes)}</span>
                      {r.archive_sha256 ? (
                        <>
                          {' · '}sha256 <span dir="ltr">{r.archive_sha256.slice(0, 12)}…</span>
                        </>
                      ) : null}
                    </div>
                    {r.error ? <div className="text-[12.5px] mt-1 text-danger">{r.error}</div> : null}
                  </div>
                  <div className="flex items-center gap-2 shrink-0">
                    <span
                      className={
                        r.status === 'success'
                          ? 'text-[12px] font-bold rounded-full px-2 py-0.5 bg-ok/10 text-ok-text border border-ok/30'
                          : 'text-[12px] font-bold rounded-full px-2 py-0.5 bg-soft text-muted border border-border'
                      }
                    >
                      {r.status ?? '—'}
                    </span>
                    {link ? (
                      <a
                        className="text-[13px] font-bold text-primary inline-flex items-center gap-1"
                        href={link}
                        target="_blank"
                        rel="noreferrer"
                      >
                        <ExternalLink size={15} />
                        {t('platformAdmin.backupsOpen')}
                      </a>
                    ) : (
                      <span className="text-muted text-[12.5px]">{t('platformAdmin.backupsNoLink')}</span>
                    )}
                  </div>
                </div>
              </Card>
            )
          })}
        </div>
      )}
    </div>
  )
}
