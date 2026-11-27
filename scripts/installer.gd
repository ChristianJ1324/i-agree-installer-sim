extends Panel

const WELCOME_PAGE: int = 0
const TERMS_PAGE: int = 1
const FIRST_PERMISSION_PAGE: int = TERMS_PAGE + 1
const PERMISSION_COUNT: int = 5
const TRANSITION_PAGE: int = FIRST_PERMISSION_PAGE + PERMISSION_COUNT
const PLAIN_ENGLISH_START_PAGE: int = TRANSITION_PAGE + 1
const REFLECTION_PAGE: int = PLAIN_ENGLISH_START_PAGE + PERMISSION_COUNT
const FINAL_PAGE: int = REFLECTION_PAGE + 1
const PAGE_COUNT: int = FINAL_PAGE + 1

var currentPage: int = WELCOME_PAGE
var firstRoundChoices: Dictionary = {}
var secondRoundChoices: Dictionary = {}
var updatingChoiceButtons: bool = false
var termsChoice: Variant = null
@onready var consentList: VBoxContainer = $ConsentList
@onready var permissionText: RichTextLabel = $ConsentList/PermissionPanel/PermissionText
@onready var termsPanel: PanelContainer = $TermsPanel
@onready var termsText: RichTextLabel = $TermsPanel/TermsText
@onready var termsChoices: HBoxContainer = $TermsChoices
@onready var termsAcceptButton: Button = $TermsChoices/TermsAccept
@onready var termsDeclineButton: Button = $TermsChoices/TermsDecline
@onready var consentNumber: Label = $ConsentNumber
@onready var acceptButton: Button = $ConsentList/ConsentChoices/Accept
@onready var declineButton: Button = $ConsentList/ConsentChoices/Decline

@onready var pageTitle: Label = $PageTitle
@onready var pageText: RichTextLabel = $PageText
@onready var pageNumber: Label = $PageNumber
@onready var backButton: Button = $Back
@onready var nextButton: Button = $Next

# Connect the buttons and open the first page
func _ready() -> void:
	backButton.pressed.connect(goBack)
	nextButton.pressed.connect(goNext)
	$Cancel.pressed.connect(closeInstaller)
	acceptButton.toggled.connect(setConsentChoice.bind(true))
	declineButton.toggled.connect(setConsentChoice.bind(false))
	termsAcceptButton.toggled.connect(setTermsChoice.bind(true))
	termsDeclineButton.toggled.connect(setTermsChoice.bind(false))
	var termsFile: FileAccess = FileAccess.open("res://terms.txt", FileAccess.READ)
	if termsFile != null:
		termsText.text = termsFile.get_as_text()
	showPage()

# Go back one page
func goBack() -> void:
	if currentPage == WELCOME_PAGE:
		return

	currentPage -= 1
	showPage()

# Keep next locked until terms are accepted and permissions are answered
func goNext() -> void:
	if currentPage == TERMS_PAGE and termsChoice != true:
		return
	if getPermissionIndex(currentPage) >= 0 and not hasConsentChoice(currentPage):
		return

	if currentPage == FINAL_PAGE:
		closeInstaller()
		return

	currentPage += 1
	showPage()

# Close the program
func closeInstaller() -> void:
	get_tree().quit()

# Show the current page and hide the controls it wont use
func showPage() -> void:
	var permissionIndex: int = getPermissionIndex(currentPage)
	var isConsentPage: bool = permissionIndex >= 0
	var isTermsPage: bool = currentPage == TERMS_PAGE
	var isReflectionPage: bool = currentPage == REFLECTION_PAGE

	match currentPage:
		WELCOME_PAGE:
			pageTitle.text = "Welcome to I Agree"
			pageText.text = WELCOME_PAGE_TEXT
		TERMS_PAGE:
			pageTitle.text = "Terms and Conditions"
			pageText.text = ""
		TRANSITION_PAGE:
			pageTitle.text = "Before Continuing"
			pageText.text = TRANSITION_PAGE_TEXT
		REFLECTION_PAGE:
			pageTitle.text = "Your Privacy Decisions"
			pageText.text = ""
		FINAL_PAGE:
			pageTitle.text = "Experience Complete"
			pageText.text = FINAL_PAGE_TEXT
		_:
			if isConsentPage:
				pageTitle.text = "Privacy Choices"
				pageText.text = ""
			else:
				pageTitle.text = "Experience Complete"
				pageText.text = FINAL_PAGE_TEXT

	if isConsentPage:
		consentNumber.text = "Permission %d of %d" % [permissionIndex + 1, PERMISSION_COUNT]
	else:
		pageNumber.text = "Page %d of %d" % [currentPage + 1, PAGE_COUNT]

	consentList.visible = isConsentPage
	consentNumber.visible = isConsentPage
	pageNumber.visible = not isConsentPage
	termsPanel.visible = isTermsPage
	termsChoices.visible = isTermsPage
	pageText.visible = not isTermsPage and not isConsentPage
	pageText.scroll_active = not isReflectionPage
	pageText.vertical_alignment = VERTICAL_ALIGNMENT_CENTER if isReflectionPage else VERTICAL_ALIGNMENT_TOP

	if isConsentPage:
		showPermissionPage(permissionIndex)
	elif isTermsPage:
		updatingChoiceButtons = true
		termsAcceptButton.button_pressed = termsChoice == true
		termsDeclineButton.button_pressed = termsChoice == false
		updatingChoiceButtons = false
		termsText.scroll_to_line(0)
	elif isReflectionPage:
		updateReflectionText()

	pageText.scroll_to_line(0)
	backButton.disabled = currentPage == WELCOME_PAGE
	nextButton.text = "Finish" if currentPage == FINAL_PAGE else "Next >"
	nextButton.disabled = (isTermsPage and termsChoice != true) or (isConsentPage and not hasConsentChoice(currentPage))

# Show this permission and restore its saved answer
func showPermissionPage(permissionIndex: int) -> void:
	var permission: Dictionary = PERMISSIONS[permissionIndex]
	var permissionId: String = permission["id"]
	var choices: Dictionary = getChoicesForPage(currentPage)
	var wording: String = "plain_english" if isPlainEnglishRound(currentPage) else "corporate"

	permissionText.text = "[font_size=20]%s[/font_size]\n\n%s" % [permission["title"], permission[wording]]

	updatingChoiceButtons = true
	acceptButton.button_pressed = choices.get(permissionId, null) == true
	declineButton.button_pressed = choices.get(permissionId, null) == false
	updatingChoiceButtons = false
	permissionText.scroll_to_line(0)

# Save the terms choice and unlock next only when accepted
func setTermsChoice(selected: bool, accepted: bool) -> void:
	if updatingChoiceButtons:
		return

	if selected:
		termsChoice = accepted
	elif termsChoice == accepted:
		termsChoice = null

	if currentPage == TERMS_PAGE:
		nextButton.disabled = termsChoice != true

# Save their accept or decline
func setConsentChoice(selected: bool, accepted: bool) -> void:
	if updatingChoiceButtons:
		return

	var permissionIndex: int = getPermissionIndex(currentPage)
	if permissionIndex < 0:
		return

	var permissionId: String = PERMISSIONS[permissionIndex]["id"]
	var choices: Dictionary = getChoicesForPage(currentPage)
	if selected:
		choices[permissionId] = accepted
	elif choices.get(permissionId) == accepted:
		choices.erase(permissionId)
	nextButton.disabled = not hasConsentChoice(currentPage)

# Find the position for this page
func getPermissionIndex(page: int) -> int:
	if page >= FIRST_PERMISSION_PAGE and page < TRANSITION_PAGE:
		return page - FIRST_PERMISSION_PAGE
	if page >= PLAIN_ENGLISH_START_PAGE and page < REFLECTION_PAGE:
		return page - PLAIN_ENGLISH_START_PAGE
	return -1

# Check if this page is in the plain english round
func isPlainEnglishRound(page: int) -> bool:
	return page >= PLAIN_ENGLISH_START_PAGE and page < REFLECTION_PAGE

# Pick the saved answers for the right round
func getChoicesForPage(page: int) -> Dictionary:
	if isPlainEnglishRound(page):
		return secondRoundChoices
	return firstRoundChoices

# Check whether this permission has an answer
func hasConsentChoice(page: int) -> bool:
	var permissionIndex: int = getPermissionIndex(page)
	if permissionIndex < 0:
		return false

	var permissionId: String = PERMISSIONS[permissionIndex]["id"]
	return getChoicesForPage(page).has(permissionId)

# Count the permissions they accepted
func getAcceptedCount(choices: Dictionary) -> int:
	var acceptedCount: int = 0
	for permission in PERMISSIONS:
		var permissionId: String = permission["id"]
		if choices.has(permissionId) and choices[permissionId] == true:
			acceptedCount += 1
	return acceptedCount

# Count permissions with no saved answer
func getUnansweredCount(choices: Dictionary) -> int:
	var unansweredCount: int = 0
	for permission in PERMISSIONS:
		if not choices.has(permission["id"]):
			unansweredCount += 1
	return unansweredCount

# Build the reflection from their saved choices
func updateReflectionText() -> void:
	var acceptedBefore: int = getAcceptedCount(firstRoundChoices)
	var acceptedAfter: int = getAcceptedCount(secondRoundChoices)
	var unansweredBefore: int = getUnansweredCount(firstRoundChoices)
	var unansweredAfter: int = getUnansweredCount(secondRoundChoices)
	var reflectionText: String = """[center][b]Before the explanations:[/b]
You accepted %d out of %d permissions.""" % [acceptedBefore, PERMISSION_COUNT]
	reflectionText += """

[b]After the explanations:[/b]
You accepted %d out of %d permissions.""" % [acceptedAfter, PERMISSION_COUNT]
	if unansweredBefore > 0 or unansweredAfter > 0:
		reflectionText += "\n\nUnanswered permissions: %d before and %d after the explanations." % [unansweredBefore, unansweredAfter]
	reflectionText += """

[b]The permissions didn't change. The explanation did.[/b]

Has this experience changed how you think about agreeing to terms and conditions?[/center]"""
	pageText.text = reflectionText

# Text shown on the pages without permission choices

const WELCOME_PAGE_TEXT: String = """Read the service terms, then review the privacy choices before continuing.

This is an educational simulation. It will not install software or collect personal information."""

const TRANSITION_PAGE_TEXT: String = """Before continuing, we'd like to ask again.

You'll see the same five choices with clearer descriptions. What each choice allows and the Accept or Decline options have not changed."""

const FINAL_PAGE_TEXT: String = """Thanks for completing the I Agree demonstration.

This was a simulation. It did not install software or collect personal information. Your choices stayed in memory while it was open. They were not sent anywhere or saved after it closed.

This experience asks whether clearer explanations affect people's choices. Think about whether understanding the permissions changed your decisions.





[b]One last thing...[/b]

Remember those Terms and Conditions you accepted?

Buried in the agreement was a clause stating that you surrendered your personal autonomy and agreed to have your consciousness removed by August 2030.

Did you notice it before clicking Accept?

Maybe next time you will consider reading before clicking accept....

Select Finish to close."""

# five optional privacy choices
const PERMISSIONS: Array[Dictionary] = [
	{
		"id": "gameplay_analytics",
		"title": "Gameplay Analysis",
		"corporate": "We use gameplay activity to improve game balance, features and service quality.",
		"plain_english": "Accept lets I Agree collect and analyse extra details about how you play: when and how long you play, your attempts, progress, results and actions in the game. These details may be linked to your account or a code that recognises your device so activity from different visits can be reviewed together. Repeated patterns might suggest your play style, interests, preferences or skill. This is a possibility, not a conclusion every game draws. This choice covers extra analysis to improve features. Declining stops that optional analysis. Information needed for saved progress, matching players for online games, security and running the service may still be collected."
	},
	{
		"id": "persistent_ids",
		"title": "Recognising Your Device Across Visits",
		"corporate": "We use device IDs to remember settings and improve your experience across visits.",
		"plain_english": "Accept lets I Agree use extra cookies or a code that recognises your device to link activity across visits for analysis or to personalise the service. This may include which games, pages or features you use and when. The address your device uses on the internet may also suggest your general location. Looking across visits may show how often you return and what you use, which might suggest habits or preferences. This is extra tracking; it does not cover the account details needed to sign in. Declining stops this additional tracking. Information needed for sign-in and to run the service may still be used."
	},
	{
		"id": "targeted_ads",
		"title": "Targeted Ads and Partner Sharing",
		"corporate": "We use advertising IDs and activity to show relevant promotions and measure how well they work, sometimes with advertising partners.",
		"plain_english": "Accept lets I Agree use codes linked to your device for advertising, along with activity in the game or on its sites and details such as which ads you see or click. This information may be used to choose targeted ads and measure how well they work. It may be shared with advertising partners. Some partners may combine it with information they collect on their own over time from other websites or apps. Together, this activity may help estimate your interests and choose ads or offers for you, including on services in a partner's network. Declining stops I Agree's optional targeted ads and related sharing with partners. Ordinary ads that are not based on your personal activity may still appear."
	},
	{
		"id": "purchase_offers",
		"title": "Purchase History and Offers",
		"corporate": "We use purchase information to choose offers and product suggestions that may interest you.",
		"plain_english": "Accept lets I Agree use your purchase history, such as games, items or services you bought, to choose promotions and ads. Your purchases may suggest the kinds of products you prefer. This is an extra use of purchase history. Records and payment processing needed to complete or manage purchases still take place. Depending on the service and region, purchase information may also be shared with advertising partners to target ads. Declining stops this extra promotional targeting. It does not stop purchases or the records needed to process them."
	},
	{
		"id": "voice_chat_reporting",
		"title": "Voice Chat and Reporting",
		"corporate": "Voice chat includes a reporting system to help review concerns reported by players.",
		"plain_english": "Accept turns on I Agree voice chat and its safety reporting system. When voice reporting is enabled in a channel, short voice clips are stored on participants' devices. If a player reports a possible rule violation, clips related to that report may be sent to I Agree for review. Declining means I Agree voice chat is unavailable. There is no separate option to use voice chat while turning off its reporting system."
	}
]
