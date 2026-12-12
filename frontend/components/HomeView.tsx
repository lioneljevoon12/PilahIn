import React, { useRef } from 'react';
import { motion } from 'framer-motion';
import { Camera, Image as ImageIcon, Sparkles } from 'lucide-react';
import { CATEGORY_META, HOME_GUIDE_CATEGORIES } from '../constants';
import { CategoryIcon } from './CategoryIcon';
import { HeroBinsIllustration } from './Illustrations';

interface HomeViewProps {
  sortedCount: number;
  onSelectFile: (file: File) => void;
}

export const HomeView: React.FC<HomeViewProps> = ({ sortedCount, onSelectFile }) => {
  const cameraInputRef = useRef<HTMLInputElement | null>(null);
  const galleryInputRef = useRef<HTMLInputElement | null>(null);

  const handleFileChange = (event: React.ChangeEvent<HTMLInputElement>) => {
    const file = event.target.files?.[0];
    // Reset value so the same file can be selected again if needed
    event.target.value = '';
    if (file) {
      onSelectFile(file);
    }
  };

  return (
    <motion.div
      initial={{ opacity: 0, y: 12 }}
      animate={{ opacity: 1, y: 0 }}
      exit={{ opacity: 0, y: -8 }}
      transition={{ duration: 0.25, ease: 'easeOut' }}
      className="space-y-5"
    >
      {/* Hero Card */}
      <section className="rounded-2xl bg-white p-5 shadow-sm border border-[#DCFCE7]">
        <div className="mb-4">
          <HeroBinsIllustration />
        </div>

        <div className="text-center space-y-2 mb-5">
          <h1 className="text-2xl font-extrabold tracking-tight text-[#14532D] leading-snug">
            Bingung buang sampah ke mana?
          </h1>
          <p className="text-sm text-[#4B5563] leading-relaxed">
            Foto sampahmu sekarang untuk tahu kategori, cara membuang yang benar, dan tips daur ulangnya.
          </p>
        </div>

        {/* Session Counter (shown after first sorted item) */}
        {sortedCount > 0 && (
          <motion.div
            initial={{ opacity: 0, scale: 0.96 }}
            animate={{ opacity: 1, scale: 1 }}
            transition={{ duration: 0.22 }}
            className="mb-4 flex items-center justify-center gap-2 rounded-xl bg-[#F0FDF4] border border-[#BBF7D0] px-3.5 py-2.5 text-sm font-semibold text-[#14532D]"
            aria-live="polite"
          >
            <Sparkles className="w-4 h-4 text-[#16A34A] shrink-0" aria-hidden="true" />
            <span>Kamu sudah memilah {sortedCount} sampah hari ini</span>
          </motion.div>
        )}

        {/* Dual Separate File Inputs */}
        <input
          ref={cameraInputRef}
          type="file"
          accept="image/*"
          capture="environment"
          onChange={handleFileChange}
          className="hidden"
          aria-hidden="true"
          tabIndex={-1}
        />
        <input
          ref={galleryInputRef}
          type="file"
          accept="image/*"
          onChange={handleFileChange}
          className="hidden"
          aria-hidden="true"
          tabIndex={-1}
        />

        <div className="space-y-3">
          <button
            type="button"
            onClick={() => cameraInputRef.current?.click()}
            className="w-full min-h-[54px] flex items-center justify-center gap-2.5 rounded-2xl bg-[#16A34A] px-5 py-3.5 text-base font-bold text-white shadow-sm transition-all duration-200 hover:bg-[#15803D] active:scale-[0.99] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[#16A34A] focus-visible:ring-offset-2"
          >
            <Camera className="w-5 h-5 shrink-0" aria-hidden="true" />
            <span>Ambil Foto</span>
          </button>

          <button
            type="button"
            onClick={() => galleryInputRef.current?.click()}
            className="w-full min-h-[54px] flex items-center justify-center gap-2.5 rounded-2xl border-2 border-[#16A34A] bg-white px-5 py-3.5 text-base font-bold text-[#14532D] transition-all duration-200 hover:bg-[#F0FDF4] active:scale-[0.99] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[#16A34A] focus-visible:ring-offset-2"
          >
            <ImageIcon className="w-5 h-5 shrink-0 text-[#16A34A]" aria-hidden="true" />
            <span>Unggah dari Galeri</span>
          </button>
        </div>

        <p className="mt-3 text-center text-xs text-[#6B7280]">
          Format JPG, PNG, atau WebP • Maksimal 10 MB
        </p>
      </section>

      {/* Guide Section: Kenali jenis sampah */}
      <section aria-labelledby="guide-heading" className="space-y-3">
        <div className="flex items-center justify-between px-1">
          <h2 id="guide-heading" className="text-base font-bold text-[#14532D]">
            Kenali jenis sampah
          </h2>
          <span className="text-xs font-medium text-[#15803D]">4 Kategori Utama</span>
        </div>

        <div className="grid grid-cols-2 gap-3">
          {HOME_GUIDE_CATEGORIES.map((categoryKey) => {
            const meta = CATEGORY_META[categoryKey];
            return (
              <div
                key={meta.id}
                className="rounded-2xl bg-white p-3.5 shadow-sm border border-[#E5E7EB] flex flex-col gap-2"
              >
                <div className="flex items-center gap-2">
                  <span
                    className={`w-8 h-8 rounded-xl flex items-center justify-center shrink-0 ${meta.badgeBgClass} ${meta.badgeTextClass}`}
                  >
                    <CategoryIcon category={meta.id} className="w-4 h-4" />
                  </span>
                  <span className="text-sm font-bold text-[#1F2937] leading-tight">
                    {meta.label}
                  </span>
                </div>
                <p className="text-xs text-[#4B5563] leading-relaxed">
                  {meta.examples[0]}, {meta.examples[1].toLowerCase()}
                </p>
              </div>
            );
          })}
        </div>
      </section>
    </motion.div>
  );
};
