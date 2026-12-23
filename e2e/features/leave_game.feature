# @three-players = needs three players; turn order is Petros, Giannis, Kostas

Feature: Leave game
  When a player leaves, they have 30 seconds to come back.
  The others play on as normal, and only wait if the turn reaches the player who left.
  A player who does not come back in time is out. The last player left wins.

  Rule: Leaving has to be confirmed

    Scenario: A player decides to stay
      Given a game between Petros and Giannis
      And Petros has been asked to confirm leaving
      When Petros chooses to stay
      Then the game carries on as before
      And Giannis does not see any interruption

  Rule: The other players see who left and how long they have to come back

    @three-players
    Scenario: The countdown starts the moment a player leaves
      Given a game between Petros, Giannis and Kostas
      And it is Petros's turn
      When Kostas leaves the game
      Then a 30 second countdown starts at once
      And for Petros and Giannis, Kostas's box at the top of the screen is greyed out and blurred
      And an overlay on Kostas's box says "Waiting for player" and shows the countdown
      And the rest of the screen looks and works as normal

    @three-players
    Scenario: Two players are away at the same time
      Given a game between Petros, Giannis and Kostas
      And it is Petros's turn
      And Giannis has left the game
      When Kostas leaves the game 10 seconds later
      Then Petros sees a 20 second countdown on Giannis's box
      And Petros sees a 30 second countdown on Kostas's box
      And Petros can still play their turn

  Rule: The game carries on until the turn reaches the player who left

    @three-players
    Scenario: The others keep playing
      Given a game between Petros, Giannis and Kostas
      And the fragment is "CO" with a pot of 4
      And it is Petros's turn
      And Kostas has left the game
      When Petros adds the letter "M"
      Then the fragment is "COM" with a pot of 7
      And it is Giannis's turn, with 60 seconds to play

    @three-players
    Scenario: The game waits when the turn reaches the player who left
      Given a game between Petros, Giannis and Kostas
      And the fragment is "COM"
      And it is Giannis's turn
      And Kostas left the game 12 seconds ago
      When Giannis adds the letter "P"
      Then it is Kostas's turn
      And the game waits for Kostas for the 18 seconds left on the countdown

  Rule: Leaving on your own turn does not stop the turn clock

    Scenario: The game waits at once when a player leaves on their own turn
      Given a game between Petros and Giannis
      And it is Petros's turn, with 45 seconds left
      When Petros leaves the game
      Then the game waits for Petros for up to 30 seconds
      And Petros's turn clock keeps counting down

    Scenario: Less than 30 seconds left on the turn
      Given a game between Petros and Giannis
      And it is Petros's turn, with 20 seconds left
      When Petros leaves the game
      Then Petros has 20 seconds to come back
      And the leave confirmation said so

    Scenario: The turn clock runs out while the player is away
      Given a game between Petros, Giannis and Kostas
      And it is Petros's turn, with 20 seconds left
      And Petros has left the game
      When the 20 seconds run out
      Then Petros is out of the game
      And nobody scores a timeout bonus
      And it is Giannis's turn, with 60 seconds to play

  @three-players
  Rule: A player who does not come back is out, and the round carries on

    Scenario: The countdown ends before the turn reaches the player who left
      Given a game between Petros, Giannis and Kostas
      And the fragment is "COM" with a pot of 7
      And it is Petros's turn
      And Kostas has left the game
      When Kostas's countdown runs out
      Then Kostas is out of the game
      And the fragment is still "COM" with a pot of 7
      And Petros's turn is not interrupted
      And only Petros and Giannis take turns from now on

    Scenario: The countdown ends while the game is waiting
      Given a game between Petros, Giannis and Kostas
      And the fragment is "COMP" with a pot of 10
      And the game is waiting for Kostas to take their turn
      When Kostas's countdown runs out
      Then Kostas is out of the game
      And the fragment is still "COMP" with a pot of 10
      And it is Petros's turn, with 60 seconds to play

  Rule: The last player left wins

    Scenario: The only opponent does not come back
      Given a game between Petros and Giannis
      And Giannis has 20 points
      And the fragment is "COMP" with a pot of 10
      And Petros has left the game
      When Petros's countdown runs out
      Then the game ends, even if it is Giannis's turn
      And Giannis takes the pot and wins with 30 points

    @three-players
    Scenario: The second of two opponents does not come back
      Given a game between Petros, Giannis and Kostas
      And Kostas is already out of the game
      And Petros has 15 points
      And the fragment is "COMP" with a pot of 10
      And Giannis has left the game
      When Giannis's countdown runs out
      Then the game ends
      And Petros takes the pot and wins with 25 points

    Scenario: Both players leave
      Given a game between Petros and Giannis
      And Petros has left the game
      When Giannis leaves too
      Then the game ends without a winner

    @three-players
    Scenario: All three players leave
      Given a game between Petros, Giannis and Kostas
      And Petros and Giannis have left the game
      When Kostas leaves too
      Then the game ends without a winner

  @three-players
  Rule: Leaving is not a way out of a challenge or a word call

    Scenario: The challenged player does not come back
      Given a game between Petros, Giannis and Kostas
      And Kostas has challenged Giannis on "COMP"
      And Giannis has left the game
      When Giannis's countdown runs out
      Then Giannis is out of the game
      And Kostas scores the bluff bonus of 3 points
      And Kostas starts the next round

    Scenario: The last letter came from a player who is now out
      Given a game between Petros, Giannis and Kostas
      And Giannis added the last letter of "COMP" and is now out of the game
      And it is Kostas's turn
      When Kostas challenges and confirms
      Then Kostas scores the bluff bonus of 3 points, as nobody can prove the word
      And Kostas starts the next round

    Scenario: A challenge carries on when the challenger leaves
      Given a game between Petros, Giannis and Kostas
      And Kostas has challenged Giannis on "COMP"
      And Kostas has left the game
      When Giannis answers with "COMPUTER"
      Then Giannis scores 14 points
      And the game waits for Kostas to start the next round

    Scenario: A word call carries on when the caller leaves
      Given a game between Petros, Giannis and Kostas
      And the fragment is "COMP"
      And Petros has called the word "COMPARE"
      And Petros has left the game
      When Giannis accepts
      And Kostas accepts
      Then Petros scores 12 points

    Scenario Outline: A player who still has to respond does not come back
      Given a game between Petros, Giannis and Kostas
      And <action>
      And Kostas has left the game without responding
      When Kostas's countdown runs out
      Then Kostas is out of the game
      And Kostas's response counts as "<response>"

      Examples:
        | action                                  | response |
        | Petros has called the word "COMPARE"    | accept   |
        | Giannis has challenged Petros on "COMP" | pass     |

  Rule: Losing contact with the game counts as leaving after 15 seconds

    Scenario Outline: A player loses contact with the game
      Given a game between Petros and Giannis
      When Petros <loses contact> and is away for 15 seconds
      Then Petros is treated as having left the game
      And Petros's 30 second countdown starts

      Examples:
        | loses contact             |
        | loses internet connection |
        | closes the app            |
        | switches to another app   |

    Scenario: A quick look at another app is not leaving
      Given a game between Petros and Giannis
      When Petros switches to another app and is back within 15 seconds
      Then Giannis never sees a countdown on Petros's box
      And Petros can carry on playing
