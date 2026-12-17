#!/bin/zsh -f
set -eu
print 'Castle AM   ·   Optional provider setup'
print '1. Massive for prices and market news'
print '2. Gemini for public YouTube videos'
print 'Q. Quit without changes'
read -r 'choice?Choose a provider and press Return. '
case "$choice" in
  # Existing installations store the Massive key under the original service ID.
  1) provider=benzinga; label=Massive ;;
  2) provider=gemini; label=Gemini ;;
  *) exit 0 ;;
esac
print "This saves or replaces the Castle AM $label key in your default macOS Keychain."
print 'Paste the key into the hidden password prompt, then press Return.'
print 'If asked for confirmation, paste the same key again.'
# Omit the -w argument so security reads the secret privately from the terminal.
# The key never appears in the command line, shell history or project files.
/usr/bin/security add-generic-password -U -a "$USER" -s "com.jamesgui.castleam.$provider" -l "Castle AM — $label" -T "" -w
print "Saved the $label key in Keychain. No network request was made."
print 'Restart the Castle companion to pick up a replacement key.'
