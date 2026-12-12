import React from 'react';
import { motion } from 'framer-motion';
import {
  CheckCircle2,
  Globe,
  Lightbulb,
  RotateCcw,
  TriangleAlert,
} from 'lucide-react';
import { CATEGORY_META, CONFIDENCE_LABELS } from '../constants';
import { ClassificationResult, WasteCategory } from '../types';
import { CategoryIcon } from './CategoryIcon';

interface ResultViewProps {
  result: ClassificationResult;
  previewUrl: string | null;
  onSortAnother: () => void;
}

export const ResultView: React.FC<ResultViewProps> = ({
  result,
  previewUrl,
  onSortAnother,
}) => {
  const meta = CATEGORY_META[result.category];
  const confidenceInfo = CONFIDENCE_LABELS[result.confidence];
  const isB3 = result.category === WasteCategory.B3;
  const hasRecycleTips = result.recycle_tips.length > 0;

  return (
    <motion.div
      initial={{ opacity: 0, y: 12 }}
      animate={{ opacity: 1, y: 0 }}
      exit={{ opacity: 0, y: -8 }}
      transition={{ duration: 0.25, ease: 'easeOut' }}
      className="space-y-4"
    >
      {/* Orange Safety Warning Banner for B3 */}
      {isB3 && (
        <div
          role="alert"
          className="rounded-2xl bg-[#FFF7ED] border-2 border-[#F97316] p-4 shadow-sm flex items-start gap-3"
        >
          <span className="w-9 h-9 rounded-xl bg-[#F97316] text-white flex items-center justify-center shrink-0 mt-0.5">
            <TriangleAlert className="w-5 h-5" aria-hidden="true" />
          </span>
          <div className="space-y-1">
            <h2 className="text-sm font-extrabold text-[#9A3412]">
              Peringatan Limbah B3 (Berbahaya &amp; Beracun)
            </h2>
            <p className="text-xs text-[#9A3412] leading-relaxed">
              Jangan dibuang ke tempat sampah rumah tangga biasa! Simpan terpisah di wadah aman, jauhkan dari anak-anak, dan bawa ke titik pengumpulan limbah B3 atau dropbox e-waste terdekat.
            </p>
          </div>
        </div>
      )}

      {/* Main Classification Card */}
      <section className={`rounded-2xl bg-white p-4 shadow-sm border ${meta.borderClass}`}>
        <div className="flex items-start gap-3.5">
          {previewUrl && (
            <div className="w-20 h-20 rounded-xl overflow-hidden bg-[#F3F4F6] border border-[#E5E7EB] shrink-0">
              <img
                src={previewUrl}
                alt={`Foto ${result.item_name}`}
                className="w-full h-full object-cover"
              />
            </div>
          )}

          <div className="min-w-0 flex-1 space-y-2">
            {/* Large Colored Category Badge */}
            <div className="flex flex-wrap items-center gap-2">
              <span
                className={`inline-flex items-center gap-2 rounded-xl px-3.5 py-1.5 text-sm font-extrabold shadow-sm ${meta.badgeBgClass} ${meta.badgeTextClass}`}
              >
                <CategoryIcon category={result.category} className="w-4 h-4 shrink-0" />
                <span>{meta.label}</span>
              </span>
            </div>

            {/* Item Name */}
            <h1 className="text-lg font-extrabold text-[#1F2937] leading-snug break-words">
              {result.item_name}
            </h1>

            {/* Confidence Pill */}
            <div className="flex items-center gap-1.5">
              <span
                className={`inline-flex items-center gap-1.5 rounded-full px-2.5 py-0.5 text-xs font-semibold ${confidenceInfo.pillClass}`}
              >
                <span
                  className={`w-1.5 h-1.5 rounded-full ${confidenceInfo.dotClass}`}
                  aria-hidden="true"
                />
                {confidenceInfo.label}
              </span>
            </div>
          </div>
        </div>
      </section>

      {/* Disposal Steps Card */}
      <section className="rounded-2xl bg-white p-4 shadow-sm border border-[#E5E7EB] space-y-3">
        <div className="flex items-center gap-2">
          <CheckCircle2 className={`w-5 h-5 shrink-0 ${meta.accentTextClass}`} aria-hidden="true" />
          <h2 className="text-base font-bold text-[#1F2937]">Cara Membuang</h2>
        </div>

        <ol className="space-y-2.5">
          {result.disposal_steps.map((step, index) => (
            <li key={index} className="flex items-start gap-3">
              <span
                className={`w-6 h-6 rounded-full text-xs font-bold flex items-center justify-center shrink-0 mt-0.5 ${meta.stepCircleClass}`}
              >
                {index + 1}
              </span>
              <p className="text-sm text-[#374151] leading-relaxed">{step}</p>
            </li>
          ))}
        </ol>
      </section>

      {/* Recycle Tips Card (hidden if empty) */}
      {hasRecycleTips && (
        <section className="rounded-2xl bg-white p-4 shadow-sm border border-[#E5E7EB] space-y-3">
          <div className="flex items-center gap-2">
            <span className="w-7 h-7 rounded-lg bg-[#FEF9C3] text-[#CA8A04] flex items-center justify-center shrink-0">
              <Lightbulb className="w-4 h-4" aria-hidden="true" />
            </span>
            <h2 className="text-base font-bold text-[#1F2937]">Tips Daur Ulang</h2>
          </div>

          <ul className="space-y-2">
            {result.recycle_tips.map((tip, index) => (
              <li key={index} className="flex items-start gap-2.5 text-sm text-[#374151] leading-relaxed">
                <span
                  className="w-1.5 h-1.5 rounded-full bg-[#16A34A] shrink-0 mt-2"
                  aria-hidden="true"
                />
                <span>{tip}</span>
              </li>
            ))}
          </ul>
        </section>
      )}

      {/* Environmental Impact Fact Card */}
      <section className="rounded-2xl bg-[#F0FDF4] p-4 border border-[#BBF7D0] space-y-2">
        <div className="flex items-center gap-2">
          <span className="w-7 h-7 rounded-lg bg-[#16A34A] text-white flex items-center justify-center shrink-0">
            <Globe className="w-4 h-4" aria-hidden="true" />
          </span>
          <h2 className="text-base font-bold text-[#14532D]">Tahukah Kamu?</h2>
        </div>
        <p className="text-sm text-[#14532D] leading-relaxed">{result.impact_fact}</p>
      </section>

      {/* Primary Action: Pilah Sampah Lain */}
      <div className="pt-1">
        <button
          type="button"
          onClick={onSortAnother}
          className="w-full min-h-[54px] flex items-center justify-center gap-2.5 rounded-2xl bg-[#16A34A] px-5 py-3.5 text-base font-bold text-white shadow-sm transition-all duration-200 hover:bg-[#15803D] active:scale-[0.99] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[#16A34A] focus-visible:ring-offset-2"
        >
          <RotateCcw className="w-5 h-5 shrink-0" aria-hidden="true" />
          <span>Pilah Sampah Lain</span>
        </button>
      </div>
    </motion.div>
  );
};
