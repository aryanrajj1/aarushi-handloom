import type { Metadata } from 'next';
import './globals.css';
export const metadata: Metadata = { title: 'AARUSHI HANDLOOM | Men’s Wear', description: 'Discover men’s fashion at AARUSHI HANDLOOM, Bekapur, Munger.' };
export default function RootLayout({ children }: Readonly<{ children: React.ReactNode }>) { return <html lang="en"><body>{children}</body></html>; }
