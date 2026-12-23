# @three-players = needs three players; turn order is Petros, Giannis, Kostas

Feature: Rejoin game
  A player who left has 30 seconds to come back.
  The others may have played on in the meantime, so they return to the game as it is now.

  Rule: The player is offered a way back

    Scenario: The home screen offers to rejoin
      Given a game between Petros and Giannis
      And the fragment is "COMP" with a pot of 10
      When Petros leaves the game
      Then Petros is asked on the home screen to rejoin the game against Giannis
      And Petros sees the fragment "COMP", the pot of 10 and a 30 second countdown

    Scenario: Reopening the app offers to rejoin
      Given a game between Petros and Giannis
      And Petros closed the app and is treated as having left the game
      When Petros reopens the app with 12 seconds left to rejoin
      Then Petros is asked to rejoin the game against Giannis
      And the countdown shows 12 seconds

    Scenario: Returning to an app in the background rejoins automatically
      Given a game between Petros and Giannis
      And Petros left the app in the background and is treated as having left the game
      When Petros returns to the app while there is still time to rejoin
      Then Petros is back in the game without being asked

  Rule: The player returns to the game as it is now

    @three-players
    Scenario: The other players see that the player is back
      Given a game between Petros, Giannis and Kostas
      And Kostas has left the game
      When Kostas rejoins in time
      Then the overlay and countdown disappear from Kostas's box
      And Kostas's box looks normal again for Petros and Giannis

    @three-players
    Scenario: The others played on while the player was away
      Given a game between Petros, Giannis and Kostas
      And the fragment is "CO" with a pot of 4
      And it is Petros's turn
      And Kostas has left the game
      And Petros has added the letter "M"
      When Kostas rejoins in time
      Then Kostas sees the fragment "COM" and a pot of 7
      And it is still Giannis's turn, with their turn clock unchanged

    @three-players
    Scenario: The turn arrived while the player was away
      Given a game between Petros, Giannis and Kostas
      And Kostas left the game before their turn
      And the game is now waiting for Kostas to take their turn
      When Kostas rejoins in time
      Then it is Kostas's turn, with 60 seconds to play

    # The turn clock kept running while they were away
    Scenario Outline: A player who left on their own turn gets what is left on the clock
      Given a game between Petros and Giannis
      And Petros left on their own turn with <left> seconds on the turn clock
      When Petros rejoins <away> seconds later
      Then Petros has <resumed> seconds to play

      Examples:
        | left | away | resumed |
        | 45   | 20   | 25      |
        | 20   | 15   | 5       |

    # A second timeout on the same turn counts as leaving, with a new turn
    Scenario: A player who timed out twice comes back
      Given a game between Petros and Giannis
      And Petros's turn ran out twice, so Petros is treated as having left
      When Petros confirms and rejoins 10 seconds later
      Then Petros has 50 seconds to play

    Scenario: A challenged player still has to answer
      Given a game between Petros and Giannis
      And Petros has challenged Giannis on "COMP"
      And Giannis left the game with 18 seconds left to answer
      When Giannis rejoins in time
      Then Giannis still has to answer the challenge on "COMP"
      And Giannis has 18 seconds to answer

    @three-players
    Scenario: A player still has to respond to a word call
      Given a game between Petros, Giannis and Kostas
      And the fragment is "COMP"
      And Petros has called the word "COMPARE"
      And Kostas left the game with 12 seconds left to respond
      And Giannis has accepted while Kostas was away
      When Kostas rejoins in time
      Then Kostas has 12 seconds to respond to "COMPARE"
      And Giannis's response still counts

    @three-players
    Scenario: One of two players who left comes back
      Given a game between Petros, Giannis and Kostas
      And Giannis has left the game
      And Kostas left 10 seconds later
      When Giannis rejoins in time
      Then Giannis's box looks normal again
      And Kostas's box still shows their countdown
      And the game carries on until the turn reaches Kostas

  Rule: The way back closes when the countdown ends or the player declines

    Scenario: The player comes back too late
      Given a game between Petros and Giannis
      And Petros has left the game
      When Petros's countdown runs out
      Then Petros can no longer rejoin
      And Petros sees that Giannis won

    Scenario: The player declines to rejoin
      Given a game between Petros and Giannis
      And Petros has been asked to rejoin the game
      When Petros declines
      Then Petros is out of the game at once
      And Giannis wins without waiting for the countdown
