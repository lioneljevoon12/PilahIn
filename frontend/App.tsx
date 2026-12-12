import React, { useCallback, useState } from 'react';
import { AnimatePresence } from 'framer-motion';
import { ErrorView } from './components/ErrorView';
import { Footer } from './components/Footer';
import { Header } from './components/Header';
import { HomeView } from './components/HomeView';
import { LoadingView } from './components/LoadingView';
import { ResultView } from './components/ResultView';
import { classifyWasteImage, ClassifyServiceError } from './services/classifyService';
import {
  AppErrorState,
  AppView,
  ClassificationResult,
  PreparedImage,
  WasteCategory,
} from './types';
import { ImageValidationError, validateAndCompressImage } from './utils/imageUtils';

export function App() {
  const [view, setView] = useState<AppView>('home');
  const [preparedImage, setPreparedImage] = useState<PreparedImage | null>(null);
  const [result, setResult] = useState<ClassificationResult | null>(null);
  const [errorState, setErrorState] = useState<AppErrorState | null>(null);
  const [sortedCount, setSortedCount] = useState<number>(0);

  const runClassification = useCallback(async (image: PreparedImage) => {
    setView('loading');
    setErrorState(null);

    try {
      const classification = await classifyWasteImage(image);
      setResult(classification);
      if (classification.category !== WasteCategory.TIDAK_YAKIN) {
        setSortedCount((prev) => prev + 1);
      }
      setView('result');
    } catch (err) {
      if (err instanceof ClassifyServiceError) {
        setErrorState({
          kind: err.kind,
          title: err.title,
          message: err.message,
          detail: err.detail,
          canRetryCurrentImage: err.kind !== 'invalid_file',
        });
      } else {
        setErrorState({
          kind: 'server_error',
          title: 'Gagal menganalisis foto',
          message: 'Terjadi kendala saat memproses fotomu. Silakan coba lagi.',
          detail: err instanceof Error ? `${err.name}: ${err.message}` : String(err),
          canRetryCurrentImage: true,
        });
      }
      setView('error');
    }
  }, []);

  const handleSelectFile = useCallback(
    async (file: File) => {
      setErrorState(null);
      setResult(null);

      try {
        const compressed = await validateAndCompressImage(file);
        setPreparedImage(compressed);
        await runClassification(compressed);
      } catch (err) {
        setPreparedImage(null);
        if (err instanceof ImageValidationError) {
          setErrorState({
            kind: 'invalid_file',
            title: 'File foto tidak sesuai',
            message: err.message,
            canRetryCurrentImage: false,
          });
        } else {
          setErrorState({
            kind: 'invalid_file',
            title: 'Gagal memproses foto',
            message: 'Foto tidak dapat diproses. Pastikan file berupa gambar JPG, PNG, atau WebP.',
            detail: err instanceof Error ? `${err.name}: ${err.message}` : String(err),
            canRetryCurrentImage: false,
          });
        }
        setView('error');
      }
    },
    [runClassification]
  );

  const handleResetToHome = useCallback(() => {
    if (view === 'loading') return;
    setPreparedImage(null);
    setResult(null);
    setErrorState(null);
    setView('home');
  }, [view]);

  const handleRetryCurrentImage = useCallback(() => {
    if (preparedImage) {
      void runClassification(preparedImage);
    } else {
      handleResetToHome();
    }
  }, [preparedImage, runClassification, handleResetToHome]);

  return (
    <div className="min-h-screen bg-[#F0FDF4] text-[#1F2937] font-['Plus_Jakarta_Sans','Inter',sans-serif]">
      <div className="mx-auto flex min-h-screen w-full max-w-[480px] flex-col">
        <Header onGoHome={handleResetToHome} disabled={view === 'loading'} />

        <main className="flex-1 px-4 pt-2 pb-2">
          <AnimatePresence mode="wait">
            {view === 'home' && (
              <HomeView
                key="home"
                sortedCount={sortedCount}
                onSelectFile={handleSelectFile}
              />
            )}

            {view === 'loading' && (
              <LoadingView
                key="loading"
                previewUrl={preparedImage?.previewUrl ?? null}
              />
            )}

            {view === 'result' && result && (
              <ResultView
                key="result"
                result={result}
                previewUrl={preparedImage?.previewUrl ?? null}
                onSortAnother={handleResetToHome}
              />
            )}

            {view === 'error' && errorState && (
              <ErrorView
                key="error"
                error={errorState}
                onRetry={handleRetryCurrentImage}
                onGoHome={handleResetToHome}
              />
            )}
          </AnimatePresence>
        </main>

        <Footer />
      </div>
    </div>
  );
}

export default App;
