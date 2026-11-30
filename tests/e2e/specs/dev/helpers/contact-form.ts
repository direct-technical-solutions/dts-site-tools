// Whether the site tested has a contact form. bin/test sets CONTACT_FORM_MESSAGES, the form's
// messages file, only for a site with config/contact-form.txt (contact_form_browser_options in
// tools/left-out-tests.sh), so the variable is the specs' one sign of it; without a form,
// bin/test also leaves out the specs in contact-form/.
export function siteHasContactForm(): boolean {
	return (process.env.CONTACT_FORM_MESSAGES ?? '') !== '';
}
