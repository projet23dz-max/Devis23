// Langue de l'interface (FR / AR / EN). Les documents (devis, proforma, facture) restent en français.
// Clé = texte français ; texte absent du dictionnaire : affiché en français.
const AR = {
  'Documents': 'المستندات', 'Suivi': 'المتابعة', 'Clients': 'الزبائن', 'Catalogue': 'الكتالوج', 'Réglages': 'الإعدادات',
  'Mes documents': 'مستنداتي', 'Bonjour': 'مرحبا', 'Nouveau': 'جديد', 'Nouveau document': 'مستند جديد',
  'Tous': 'الكل', 'Devis': 'عروض الأسعار', 'Proformas': 'الفواتير الأولية', 'Factures': 'الفواتير',
  'Devis / Bon': 'عرض سعر / بون', 'Facture proforma': 'فاتورة أولية', 'Facture': 'فاتورة',
  'En attente': 'قيد الانتظار', 'Acceptés': 'المقبولة', 'Refusés': 'المرفوضة', 'Expirés': 'المنتهية', 'Annulés': 'الملغاة', 'Transformés': 'المحوّلة',
  'Brouillon': 'مسودة', 'Envoyé': 'مُرسل', 'Accepté': 'مقبول', 'Refusé': 'مرفوض', 'Expiré': 'منتهي', 'Annulé': 'ملغى', 'Émise': 'صادرة', 'Annulée': 'ملغاة',
  'Non payée': 'غير مدفوعة', 'Partiellement payée': 'مدفوعة جزئياً', 'Payée': 'مدفوعة', 'En retard': 'متأخرة',
  'Reste à encaisser': 'المتبقي للتحصيل', 'Encaissé ce mois': 'المحصّل هذا الشهر', 'À encaisser': 'للتحصيل', 'Partielles': 'الجزئية', 'Payées': 'المدفوعة', 'Toutes': 'الكل',
  'Enregistrer': 'حفظ', 'Annuler': 'إلغاء', 'Retour': 'رجوع', 'Fermer': 'إغلاق', 'Confirmer': 'تأكيد', 'Modifier': 'تعديل', 'Supprimer': 'حذف', 'Rechercher': 'بحث',
  'Choisir l\'entreprise': 'اختيار الشركة', 'Changer d\'entreprise': 'تغيير الشركة', 'Entreprise de travail': 'شركة العمل',
  'Rechercher un réglage…': 'ابحث عن إعداد…',
  'Mon compte': 'حسابي', 'Entreprises': 'الشركات', 'Finances': 'المالية', 'Sécurité et sauvegardes': 'الأمان والنسخ الاحتياطي', 'Connexion et mises à jour': 'الاتصال والتحديثات',
  'Profil': 'الملف الشخصي', 'Langue': 'اللغة', 'Mot de passe': 'كلمة المرور', 'Apparence': 'المظهر',
  'Informations': 'المعلومات', 'Logo': 'الشعار', 'Mise en page': 'تخطيط المستند', 'Numérotation': 'الترقيم', 'Partage': 'المشاركة',
  'TVA / IFU': 'الرسم على القيمة المضافة / IFU', 'Devis et conditions': 'العروض والشروط', 'Paiement': 'الدفع', 'Droit de timbre': 'حق الطابع',
  'Utilisateurs et permissions': 'المستخدمون والصلاحيات', 'Sauvegardes': 'النسخ الاحتياطي', 'Journal': 'السجل',
  'Adresses du serveur': 'عناوين الخادم', 'Mises à jour': 'التحديثات',
  'Se déconnecter': 'تسجيل الخروج', 'Changer le mot de passe': 'تغيير كلمة المرور',
  'Transformer en facture': 'تحويل إلى فاتورة', 'Enregistrer un paiement': 'تسجيل دفعة', 'Paiements': 'الدفعات',
  'Télécharger PDF': 'تحميل PDF', 'Envoyer WhatsApp': 'إرسال واتساب', 'Actions': 'الإجراءات',
  'Total payé': 'المدفوع', 'Reste': 'المتبقي', 'Échéance': 'تاريخ الاستحقاق',
  'Articles': 'المواد', 'Packs': 'الحزم', 'Catégories': 'الفئات', 'Archivés': 'المؤرشفة', 'Actifs': 'النشطون',
  'Client': 'الزبون', 'Objet': 'الموضوع', 'Aperçu et envoi': 'المعاينة والإرسال',
};
const EN = {
  'Documents': 'Documents', 'Suivi': 'Follow-up', 'Clients': 'Clients', 'Catalogue': 'Catalog', 'Réglages': 'Settings',
  'Mes documents': 'My documents', 'Bonjour': 'Hello', 'Nouveau': 'New', 'Nouveau document': 'New document',
  'Tous': 'All', 'Devis': 'Quotes', 'Proformas': 'Proformas', 'Factures': 'Invoices',
  'Devis / Bon': 'Quote / Voucher', 'Facture proforma': 'Proforma invoice', 'Facture': 'Invoice',
  'En attente': 'Pending', 'Acceptés': 'Accepted', 'Refusés': 'Refused', 'Expirés': 'Expired', 'Annulés': 'Cancelled', 'Transformés': 'Converted',
  'Brouillon': 'Draft', 'Envoyé': 'Sent', 'Accepté': 'Accepted', 'Refusé': 'Refused', 'Expiré': 'Expired', 'Annulé': 'Cancelled', 'Émise': 'Issued', 'Annulée': 'Cancelled',
  'Non payée': 'Unpaid', 'Partiellement payée': 'Partly paid', 'Payée': 'Paid', 'En retard': 'Overdue',
  'Reste à encaisser': 'Outstanding', 'Encaissé ce mois': 'Collected this month', 'À encaisser': 'Open', 'Partielles': 'Partial', 'Payées': 'Paid', 'Toutes': 'All',
  'Enregistrer': 'Save', 'Annuler': 'Cancel', 'Retour': 'Back', 'Fermer': 'Close', 'Confirmer': 'Confirm', 'Modifier': 'Edit', 'Supprimer': 'Delete', 'Rechercher': 'Search',
  'Choisir l\'entreprise': 'Choose the company', 'Changer d\'entreprise': 'Switch company', 'Entreprise de travail': 'Working company',
  'Rechercher un réglage…': 'Search a setting…',
  'Mon compte': 'My account', 'Entreprises': 'Companies', 'Finances': 'Finance', 'Sécurité et sauvegardes': 'Security and backups', 'Connexion et mises à jour': 'Connection and updates',
  'Profil': 'Profile', 'Langue': 'Language', 'Mot de passe': 'Password', 'Apparence': 'Appearance',
  'Informations': 'Details', 'Logo': 'Logo', 'Mise en page': 'Document layout', 'Numérotation': 'Numbering', 'Partage': 'Sharing',
  'TVA / IFU': 'VAT / IFU', 'Devis et conditions': 'Quotes and terms', 'Paiement': 'Payment', 'Droit de timbre': 'Stamp duty',
  'Utilisateurs et permissions': 'Users and permissions', 'Sauvegardes': 'Backups', 'Journal': 'Audit log',
  'Adresses du serveur': 'Server addresses', 'Mises à jour': 'Updates',
  'Se déconnecter': 'Sign out', 'Changer le mot de passe': 'Change password',
  'Transformer en facture': 'Convert to invoice', 'Enregistrer un paiement': 'Record a payment', 'Paiements': 'Payments',
  'Télécharger PDF': 'Download PDF', 'Envoyer WhatsApp': 'Send on WhatsApp', 'Actions': 'Actions',
  'Total payé': 'Paid', 'Reste': 'Remaining', 'Échéance': 'Due date',
  'Articles': 'Items', 'Packs': 'Packs', 'Catégories': 'Categories', 'Archivés': 'Archived', 'Actifs': 'Active',
  'Client': 'Client', 'Objet': 'Subject', 'Aperçu et envoi': 'Preview and send',
};
const DICT = { ar: AR, en: EN };
let lang = localStorage.getItem('dv.lang') || 'fr';
export const getLang = () => lang;
export function setLang(l) {
  lang = ['fr', 'ar', 'en'].includes(l) ? l : 'fr';
  localStorage.setItem('dv.lang', lang);
  document.documentElement.lang = lang;
  document.documentElement.dir = lang === 'ar' ? 'rtl' : 'ltr';
}
export const t = (fr) => (DICT[lang] && DICT[lang][fr]) || fr;
setLang(lang);
